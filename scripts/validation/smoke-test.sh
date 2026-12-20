#!/usr/bin/env bash

set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8081}"
CART_ID="smoke-$(date +%s)-$$"

echo "========== SMOKE TEST =========="

curl -fsS --max-time 10 \
    "$BASE_URL/health/live" >/dev/null

echo "[PASS] Liveness"

curl -fsS --max-time 10 \
    "$BASE_URL/health/ready" >/dev/null

echo "[PASS] Readiness"

curl -fsS --max-time 10 \
    "$BASE_URL/api/products/1" >/dev/null

echo "[PASS] Product retrieval"

STATUS=$(curl -sS --max-time 10 \
    -o /dev/null \
    -w '%{http_code}' \
    "$BASE_URL/api/products/1000000000")

test "$STATUS" = "404"

echo "[PASS] Missing product"

STATUS=$(curl -sS --max-time 10 \
    -o /dev/null \
    -w '%{http_code}' \
    -X PUT \
    -H 'Content-Type: application/json' \
    -d '{"quantity":7}' \
    "$BASE_URL/api/carts/$CART_ID/items/1")

test "$STATUS" = "204"

echo "[PASS] Cart write"

curl -fsS --max-time 10 \
    "$BASE_URL/api/carts/$CART_ID" |
python3 -c '
import json
import sys

cart = json.load(sys.stdin)

assert cart["items"] == [{"productId": 1, "quantity": 7}]
'

echo "[PASS] Cart read and data integrity"

STATUS=$(curl -sS --max-time 10 \
    -o /dev/null \
    -w '%{http_code}' \
    -X DELETE \
    "$BASE_URL/api/carts/$CART_ID")

test "$STATUS" = "204"

echo "[PASS] Cart cleanup"

echo "ALL SMOKE TESTS PASSED"
