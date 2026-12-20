#!/usr/bin/env bash

set -euo pipefail

SCENARIO="${1:-baseline}"
K6_IMAGE="redis-challenge-k6:1.0.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

case "$SCENARIO" in

    baseline)
        RATE=10
        DURATION=30s
        ;;

    load)
        RATE=50
        DURATION=60s
        ;;

    failover)
        RATE=30
        DURATION=90s
        ;;

    *)
        echo "Usage: $0 [baseline|load|failover]"
        exit 1
        ;;
esac

RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"

RESULTS="$ROOT_DIR/docs/testing/evidence/load-testing/$SCENARIO-$RUN_ID"

mkdir -p "$RESULTS"

echo "========== LOAD TEST =========="
echo "Scenario: $SCENARIO"
echo "Arrival rate: $RATE iterations/s"
echo "Duration: $DURATION"
echo "Results: $RESULTS"

docker image inspect "$K6_IMAGE" >/dev/null

curl -fsS --max-time 10 \
    http://127.0.0.1:8081/health/ready

echo

cd "$ROOT_DIR"

docker stats --no-stream $(docker compose ps -q) \
    > "$RESULTS/resources-before.txt"

RESULT=0

docker run --rm \
    --pull never \
    --network host \
    --user "$(id -u):$(id -g)" \
    -v "$ROOT_DIR/tests/performance/scenarios:/tests:ro" \
    -v "$RESULTS:/results" \
    -e RATE="$RATE" \
    -e DURATION="$DURATION" \
    -e RUN_ID="$RUN_ID" \
    "$K6_IMAGE" \
    run \
    --no-usage-report \
    --summary-export=/results/summary.json \
    /tests/mixed.js 2>&1 |
    tee "$RESULTS/console.txt" || RESULT=$?

docker stats --no-stream $(docker compose ps -q) \
    > "$RESULTS/resources-after.txt"

echo "k6 exit code: $RESULT"
echo "Evidence saved to: $RESULTS"

exit "$RESULT"
