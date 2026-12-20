#!/usr/bin/env bash

set -euo pipefail

BACKUP_DIR="$(realpath "${1:?Backup directory is required}")"
CART_ID="${2:?Cart ID is required}"
EXPECTED_QUANTITY="${3:?Expected quantity is required}"

IMAGE="redis:7.4.12-alpine"
EVIDENCE="docs/testing/evidence/backup-restore"

mkdir -p "$EVIDENCE"

CID=""

cleanup() {
    local rc=$?
    if [[ -n "$CID" ]]; then
        if ((rc != 0)); then
            docker inspect -f 'state={{.State.Status}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}} error={{.State.Error}}' "$CID" || true
            docker logs --tail 60 "$CID" 2>&1 || true
        fi
        docker rm -fv "$CID" >/dev/null 2>&1 || true
    fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
rm -f "$EVIDENCE/restore-result.txt"

echo "========== VALIDATE BACKUP =========="

(
    cd "$BACKUP_DIR"
    sha256sum -c SHA256SUMS
)

echo "========== START ISOLATED REDIS =========="

# Measure container creation, RDB transfer and readiness polling, not wall time.
monotonic_ms() { python3 -c 'import time; print(time.monotonic_ns() // 1000000)'; }
START_MS=$(monotonic_ms)

CID=$(docker create --pull never --network none \
    --user redis --entrypoint /bin/sh --workdir /tmp \
    --memory 512m --cpus 0.5 --cap-drop ALL \
    --security-opt no-new-privileges:true \
    --tmpfs /tmp:rw,noexec,nosuid,nodev,size=256m,mode=1777 \
    "$IMAGE" -ec '
        for n in $(seq 1 120); do
            if [ -f /tmp/dump.rdb ]; then
                exec redis-server --bind 127.0.0.1 --protected-mode yes \
                    --dir /tmp --dbfilename dump.rdb --appendonly no --save ""
            fi
            sleep 1
        done
        echo "RDB transfer timed out" >&2
        exit 1
    ')
docker start "$CID" >/dev/null
# Stream the validated snapshot to a private file, then publish it atomically.
expected=$(sha256sum "$BACKUP_DIR/dump.rdb" | cut -d ' ' -f1)
docker exec -i "$CID" /bin/sh -ec '
    umask 077
    cat > /tmp/restore.part
    echo "$1  /tmp/restore.part" | sha256sum -c -
    mv /tmp/restore.part /tmp/dump.rdb
' sh "$expected" < "$BACKUP_DIR/dump.rdb"

READY=0

for attempt in $(seq 1 30); do

    if docker exec "$CID" redis-cli PING 2>/dev/null |
        grep -qx PONG
    then
        READY=1
        break
    fi

    [[ $(docker inspect -f '{{.State.Running}}' "$CID") == true ]] || break
    sleep 1
done

if [[ "$READY" != 1 ]]; then
    echo "Redis did not become ready" >&2
    exit 1
fi

END_MS=$(monotonic_ms)

RESTORE_TIME_MS=$((END_MS - START_MS))

echo "[PASS] Restored Redis is ready."

echo "========== VERIFY RESTORED DATA =========="

KEY_COUNT=$(docker exec "$CID" redis-cli DBSIZE)

TYPE=$(docker exec "$CID" \
    redis-cli --raw TYPE "shop:cart:$CART_ID")

[[ $TYPE == hash ]] || { echo "Expected cart hash, got $TYPE"; exit 1; }

ACTUAL_QUANTITY=$(docker exec "$CID" \
    redis-cli --raw HGET "shop:cart:$CART_ID" 1)

[[ $ACTUAL_QUANTITY == "$EXPECTED_QUANTITY" ]] || { echo "Quantity mismatch"; exit 1; }

TTL=$(docker exec "$CID" \
    redis-cli TTL "shop:cart:$CART_ID")

[[ $TTL -gt 0 ]] || { echo "Invalid TTL: $TTL"; exit 1; }

echo "========== SAVE EVIDENCE =========="

{
    echo "Backup=$(basename "$BACKUP_DIR")"
    echo "CartId=$CART_ID"
    echo "ExpectedQuantity=$EXPECTED_QUANTITY"
    echo "ActualQuantity=$ACTUAL_QUANTITY"
    echo "RestoredKeys=$KEY_COUNT"
    echo "RemainingTTL=$TTL"
    echo "ObservedRestoreStartupTimeMs=$RESTORE_TIME_MS"
    echo "Network=none"
    echo "Result=PASS"
} | tee "$EVIDENCE/restore-result.txt"

echo "[PASS] Redis backup restoration validated."
