import os
from pathlib import Path

from flask import Flask, jsonify, request

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 4096


def connect():
    import psycopg
    from psycopg.rows import dict_row

    password = Path(os.getenv("DB_PASSWORD_FILE", "/run/secrets/db_password")).read_text().strip()
    return psycopg.connect(
        host=os.getenv("DB_HOST", "db"), port=os.getenv("DB_PORT", "5432"),
        dbname=os.getenv("DB_NAME", "releaseledger"),
        user=os.getenv("DB_USER", "ledger"), password=password,
        connect_timeout=3, sslmode=os.getenv("DB_SSLMODE", "disable"),
        row_factory=dict_row,
    )


@app.after_request
def headers(response):
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    return response


@app.errorhandler(413)
def too_large(_error):
    return jsonify(error="Request exceeds 4 KiB"), 413


@app.get("/healthz")
def liveness():
    return jsonify(status="ok")


@app.get("/readyz")
def readiness():
    try:
        with connect() as conn:
            conn.execute("SELECT id FROM products LIMIT 1")
    except Exception:
        app.logger.warning("Database readiness check failed")
        return jsonify(status="not_ready"), 503
    return jsonify(status="ready")


@app.get("/api/releases")
def list_releases():
    with connect() as conn:
        rows = conn.execute(
            "SELECT id, service, version, created_at FROM releases ORDER BY id DESC LIMIT 50"
        ).fetchall()
    return jsonify(rows)


@app.post("/api/releases")
def add_release():
    if not request.is_json:
        return jsonify(error="Expected application/json"), 415
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify(error="Expected a JSON object"), 400
    service, version = data.get("service"), data.get("version")
    if not isinstance(service, str) or not isinstance(version, str):
        return jsonify(error="Service and version are required"), 400
    service, version = service.strip(), version.strip()
    if not 1 <= len(service) <= 80 or not 1 <= len(version) <= 40:
        return jsonify(error="Service: 1–80 characters; version: 1–40 characters"), 400
    with connect() as conn:
        row = conn.execute(
            "INSERT INTO releases (service,version) VALUES (%s,%s) RETURNING id",
            (service, version),
        ).fetchone()
    return jsonify(row), 201

@app.get("/api/catalog")
def catalog():
    with connect() as conn:
        rows = conn.execute("SELECT id,name,price_cents,stock FROM products ORDER BY id LIMIT 50").fetchall()
    return jsonify(rows)


@app.post("/api/orders")
def create_order():
    if not request.is_json:
        return jsonify(error="Expected application/json"), 415
    data = request.get_json(silent=True)
    if not isinstance(data, dict) or type(data.get("product_id")) is not int or type(data.get("quantity")) is not int:
        return jsonify(error="Expected integer product_id and quantity"), 400
    product_id, quantity = data["product_id"], data["quantity"]
    if not 1 <= product_id <= 2147483647 or not 1 <= quantity <= 10:
        return jsonify(error="Invalid product or quantity"), 400
    with connect() as conn:
        item = conn.execute(
            "UPDATE products SET stock=stock-%s WHERE id=%s AND stock >= %s RETURNING price_cents",
            (quantity, product_id, quantity),
        ).fetchone()
        if item is None:
            return jsonify(error="Product unavailable or insufficient stock"), 409
        order = conn.execute(
            "INSERT INTO orders (product_id,quantity,unit_price_cents) VALUES (%s,%s,%s) RETURNING id",
            (product_id,quantity,item["price_cents"]),
        ).fetchone()
    return jsonify(order), 201
