#!/usr/bin/env bash

set -euo pipefail

EVIDENCE="docs/testing/evidence/load-testing"
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"

EVENTS="$EVIDENCE/failover-events-$RUN_ID.txt"
RUN_LOG="$EVIDENCE/failover-run-$RUN_ID.txt"
RESOURCES="$EVIDENCE/failover-resources-$RUN_ID.txt"

mkdir -p "$EVIDENCE"

STOPPED=0
LOAD_PID=""

event() {
    echo "$(date -u +%FT%TZ) | $*" | tee -a "$EVENTS"
}

cleanup() {
    if [[ "$STOPPED" == 1 ]]; then
        docker compose start app || true
    fi

    if [[ -n "$LOAD_PID" ]]; then
        wait "$LOAD_PID" 2>/dev/null || true
    fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

event "========== BASELINE =========="

bash scripts/validation/smoke-test.sh

for service in app app2; do
    test "$(docker inspect \
        --format '{{.State.Health.Status}}' \
        "$(docker compose ps -q "$service")")" = healthy
done

event "========== START LOAD TEST =========="

bash tests/performance/run-load-test.sh failover \
    > "$RUN_LOG" 2>&1 &

LOAD_PID=$!

STARTED=0

for attempt in $(seq 1 30); do

    kill -0 "$LOAD_PID"

    if grep -q 'complete and 0 interrupted iterations' "$RUN_LOG"; then
        STARTED=1
        break
    fi

    sleep 1
done

test "$STARTED" -eq 1

event "Load generation confirmed."

sleep 15

kill -0 "$LOAD_PID"

event "========== STOP APPLICATION 1 =========="

STOPPED=1

docker compose stop app

event "Application 1 stopped."

docker compose ps

sleep 20

event "========== RESOURCE USAGE DURING FAILURE =========="

docker stats --no-stream $(docker compose ps -q) \
    > "$RESOURCES"

event "========== SMOKE TEST DURING FAILURE =========="

bash scripts/validation/smoke-test.sh

sleep 20

kill -0 "$LOAD_PID"

event "========== RESTORE APPLICATION 1 =========="

docker compose start app
STOPPED=0

event "Application 1 started."

RESULT=0

wait "$LOAD_PID" || RESULT=$?
LOAD_PID=""

event "Load test exit code: $RESULT"

event "========== FINAL SMOKE TEST =========="

bash scripts/validation/smoke-test.sh

tail -40 "$RUN_LOG"

event "Evidence: $EVIDENCE"

exit "$RESULT"
