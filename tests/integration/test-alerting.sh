#!/usr/bin/env bash

set -euo pipefail

PROMETHEUS="http://127.0.0.1:9091"
ALERTMANAGER="http://127.0.0.1:9094"
EVIDENCE="docs/testing/evidence/alerting"

mkdir -p "$EVIDENCE"

STOPPED=0

cleanup() {
    if [[ "$STOPPED" == 1 ]]; then
        docker compose start app || true
    fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

check_alerts() {
    local state="$1"

    curl -fsS --max-time 5 \
        "$PROMETHEUS/api/v1/alerts" \
        > "$EVIDENCE/prometheus-$state.json" || return 1

    curl -fsS --max-time 5 \
        "$ALERTMANAGER/api/v2/alerts" \
        > "$EVIDENCE/alertmanager-$state.json" || return 1

    python3 - "$state" "$EVIDENCE" <<'PY'
import json
import sys
from pathlib import Path

state = sys.argv[1]
directory = Path(sys.argv[2])

prometheus = json.loads(
    (directory / f"prometheus-{state}.json").read_text()
)["data"]["alerts"]

alertmanager = json.loads(
    (directory / f"alertmanager-{state}.json").read_text()
)

def matches(alert):
    labels = alert["labels"]
    return (
        labels.get("alertname") == "ApplicationReplicaDown"
        and labels.get("instance") == "app:8080"
    )

prom_alerts = [a for a in prometheus if matches(a)]
am_alerts = [a for a in alertmanager if matches(a)]

if state == "firing":
    valid = (
        any(a.get("state") == "firing" for a in prom_alerts)
        and any(a.get("status", {}).get("state") == "active"
                for a in am_alerts)
    )
else:
    valid = (
        not prom_alerts
        and not am_alerts
    )

sys.exit(0 if valid else 1)
PY
}

wait_for_state() {
    local state="$1"

    for attempt in $(seq 1 30); do

        echo "Waiting for $state: $attempt/30"

        if check_alerts "$state"; then
            echo "[PASS] Alert state: $state"
            return 0
        fi

        sleep 5
    done

    echo "[FAIL] Alert did not reach state: $state"
    return 1
}

echo "========== BASELINE =========="

bash scripts/validation/smoke-test.sh

for service in app app2; do
    test "$(docker inspect \
        --format '{{.State.Health.Status}}' \
        "$(docker compose ps -q "$service")")" = healthy
done

check_alerts resolved

echo "========== STOP APPLICATION 1 =========="

STOPPED=1
docker compose stop app

echo "========== WAIT FOR FIRING ALERT =========="

wait_for_state firing

echo "========== VERIFY SERVICE AVAILABILITY =========="

bash scripts/validation/smoke-test.sh

echo "========== RESTORE APPLICATION =========="

docker compose start app
STOPPED=0

echo "========== WAIT FOR ALERT RESOLUTION =========="

wait_for_state resolved

echo "========== FINAL VALIDATION =========="

test "$(docker inspect \
    --format '{{.State.Health.Status}}' \
    "$(docker compose ps -q app)")" = healthy

bash scripts/validation/smoke-test.sh

echo "ALL ALERTING TESTS PASSED"
echo "Evidence: $EVIDENCE"
