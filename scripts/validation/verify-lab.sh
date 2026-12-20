#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

echo "========== DOCKER SERVICES =========="

for service in \
    redis redis2 redis3 sentinel1 sentinel2 sentinel3 app app2 nginx prometheus grafana \
    alertmanager redis2-exporter redis3-exporter redis-exporter blackbox-exporter
do

    CID=$(docker compose ps -q "$service")

    test -n "$CID"

    STATUS=$(docker inspect \
        --format '{{.State.Status}}' "$CID")

    test "$STATUS" = running

    echo "[PASS] $service running"

done

echo "========== HEALTH CHECKS =========="

for service in redis redis2 redis3 sentinel1 sentinel2 sentinel3 app app2; do

    STATUS=$(docker inspect \
        --format '{{.State.Health.Status}}' \
        "$(docker compose ps -q "$service")")

    test "$STATUS" = healthy

    echo "[PASS] $service healthy"

done

bash scripts/validation/redis-ha.sh check

echo "========== MONITORING SERVICES =========="

curl -fsS --max-time 5 \
    http://127.0.0.1:9091/-/ready

curl -fsS --max-time 5 \
    http://127.0.0.1:9094/-/ready

curl -fsS --max-time 5 \
    http://127.0.0.1:3001/api/health

echo

echo "========== MONITORING VALIDATION =========="

python3 - <<'PY'
import json
import time
from urllib.parse import urlencode
from urllib.request import urlopen

BASE = "http://127.0.0.1:9091"

def get(path):
    with urlopen(BASE + path, timeout=5) as response:
        return json.load(response)["data"]

def query(expression):
    params = urlencode({"query": expression})
    return get("/api/v1/query?" + params)["result"]

for attempt in range(1, 31):
    try:
        targets = get("/api/v1/targets")["activeTargets"]
        probes = query('probe_success{job="blackbox"}')
        redis = query('redis_up{job="redis"}')

        assert len(targets) == 13
        assert all(t["health"] == "up" for t in targets)

        tcp = query('probe_success{job="sentinel-tcp"}')
        assert len(tcp) == 3 and all(float(t["value"][1]) == 1 for t in tcp)
        assert len(probes) == 3
        assert all(float(p["value"][1]) == 1 for p in probes)

        assert len(redis) == 3
        assert all(float(r["value"][1]) == 1 for r in redis)

        print("[PASS] Prometheus targets: 13/13")
        print("[PASS] Blackbox probes: 3/3")
        print("[PASS] Redis connectivity")

        break

    except Exception as error:
        print(f"Waiting for monitoring: {attempt}/30")

        if attempt == 30:
            raise

        time.sleep(3)
PY

echo "========== APPLICATION SMOKE TEST =========="

bash scripts/validation/smoke-test.sh

echo "========================================"
echo " ALL LAB VALIDATION CHECKS PASSED"
echo "========================================"
