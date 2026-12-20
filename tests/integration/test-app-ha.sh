#!/usr/bin/env bash

set -euo pipefail

BASE_URL="http://127.0.0.1:8081"
EVIDENCE="docs/testing/evidence/application-ha.csv"

echo "timestamp,http_code,response_time" > "$EVIDENCE"

STOPPED=0

monitor() {
    while true; do
        printf '%s,' "$(date -u +%FT%TZ)"

        curl -s \
            --max-time 5 \
            -o /dev/null \
            -w '%{http_code},%{time_total}\n' \
            "$BASE_URL/api/products/1" || true

        sleep 1
    done
}

monitor >> "$EVIDENCE" &
MONITOR_PID=$!

cleanup() {
    kill "$MONITOR_PID" 2>/dev/null || true
    wait "$MONITOR_PID" 2>/dev/null || true

    if [[ "$STOPPED" == 1 ]]; then
        docker compose start app || true
    fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "========== NORMAL OPERATION =========="
sleep 10

echo "========== STOP APPLICATION 1 =========="
STOPPED=1
docker compose stop app

echo "========== VERIFY REMAINING APPLICATION =========="
docker compose ps

sleep 15

bash scripts/validation/smoke-test.sh

echo "========== RESTORE APPLICATION 1 =========="
docker compose start app
STOPPED=0

sleep 15

echo "========== FINAL SMOKE TEST =========="
bash scripts/validation/smoke-test.sh

kill "$MONITOR_PID" 2>/dev/null || true
wait "$MONITOR_PID" 2>/dev/null || true

echo "========== AVAILABILITY RESULTS =========="

awk -F, '
NR > 1 {
    total++
    count[$2]++

    if ($2 == 200)
        success++
}

END {
    print "Total requests:", total
    print "Successful requests:", success+0
    print "Failed requests:", total-success

    if (total)
        printf "Availability: %.2f%%\n", success/total*100

    for (code in count)
        print "HTTP", code, count[code]
}
' "$EVIDENCE"

echo "Evidence: $EVIDENCE"
