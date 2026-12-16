import unittest
from unittest.mock import MagicMock, patch

from app import app


class RouteTests(unittest.TestCase):
    def setUp(self):
        app.testing = True
        self.client = app.test_client()

    def test_liveness(self):
        self.assertEqual(self.client.get("/healthz").json, {"status": "ok"})

    def test_invalid_inputs(self):
        for payload in [[], {"service": "", "version": "1"}, {"service": "x", "version": 1}]:
            with self.subTest(payload=payload):
                self.assertEqual(self.client.post("/api/releases", json=payload).status_code, 400)

    def test_content_type(self):
        self.assertEqual(self.client.post("/api/releases", data="not json").status_code, 415)

    def test_payload_limit(self):
        self.assertEqual(self.client.post("/api/releases", json={"service": "x" * 5000}).status_code, 413)

    @patch("app.connect")
    def test_parameterized_insert(self, connect):
        db = MagicMock()
        connect.return_value.__enter__.return_value = db
        db.execute.return_value.fetchone.return_value = {"id": 4}
        response = self.client.post("/api/releases", json={"service": "release", "version": "2.0"})
        self.assertEqual(response.status_code, 201)
        self.assertEqual(db.execute.call_args.args[1], ("release", "2.0"))

    @patch("app.connect", side_effect=ConnectionError)
    def test_readiness_when_database_unavailable(self, _connect):
        self.assertEqual(self.client.get("/readyz").status_code, 503)

    def test_order_rejects_invalid_quantity(self):
        for bad in [0, 11, True, "1"]:
            with self.subTest(bad=bad):
                self.assertEqual(self.client.post("/api/orders", json={"product_id": 1, "quantity": bad}).status_code, 400)

    @patch("app.connect")
    def test_order_writes_price_from_database(self, connect):
        db = connect.return_value.__enter__.return_value
        db.execute.return_value.fetchone.side_effect = [{"price_cents": 850}, {"id": 5}]
        self.assertEqual(self.client.post("/api/orders", json={"product_id": 1, "quantity": 2}).json, {"id":5})
        self.assertEqual(db.execute.call_args_list[0].args[1], (2, 1, 2))
        self.assertEqual(db.execute.call_args_list[1].args[1], (1, 2, 850))

    @patch("app.connect")
    def test_no_order_when_stock_unavailable(self, connect):
        db = connect.return_value.__enter__.return_value
        db.execute.return_value.fetchone.return_value = None
        self.assertEqual(self.client.post("/api/orders", json={"product_id": 1, "quantity": 2}).status_code, 409)
        self.assertEqual(db.execute.call_count, 1)
