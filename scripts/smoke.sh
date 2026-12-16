#!/usr/bin/env bash
set -euo pipefail
base="${BASE_URL:-http://127.0.0.1:8080}"
curl --retry 12 --retry-all-errors --retry-delay 2 --max-time 8 -fsS "$base/readyz" >/dev/null
curl -fsS "$base/" | grep -F "Atlas Market" >/dev/null
stock() { python3 -c 'import json,sys; print(next(p["stock"] for p in json.load(sys.stdin) if p["id"] == 1))'; }
before=$(curl -fsS "$base/api/catalog" | stock)
curl -fsS -X POST "$base/api/orders" -H 'Content-Type: application/json' \
  --data '{"product_id":1,"quantity":1}' | python3 -c 'import json,sys; assert json.load(sys.stdin)["id"] > 0'
after=$(curl -fsS "$base/api/catalog" | stock)
test "$after" -eq "$((before-1))"
echo "Three-tier smoke passed: storefront, gateway, API and PostgreSQL inventory readback."
