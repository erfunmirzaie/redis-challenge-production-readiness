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
    if [[ -n "$CID" ]]; then
        docker rm -f "$CID" >/dev/null 2>&1 || true
    fi
}

trap cleanup EXIT

echo "========== VALIDATE BACKUP =========="

(
    cd "$BACKUP_DIR"
    sha256sum -c SHA256SUMS
)

echo "========== START ISOLATED REDIS =========="

START_MS=$(date +%s%3N)

CID=$(docker run --rm -d \
    --pull never \
    --network none \
    --user "$(id -u):$(id -g)" \
    --memory 512m \
    --cpus 0.5 \
    --mount "type=bind,source=$BACKUP_DIR/dump.rdb,target=/data/dump.rdb,readonly" \
    "$IMAGE" \
    redis-server \
    --bind 127.0.0.1 \
    --protected-mode yes \
    --dir /data \
    --dbfilename dump.rdb \
    --appendonly no \
    --save "")

READY=0

for attempt in $(seq 1 30); do

    if docker exec "$CID" redis-cli PING 2>/dev/null |
        grep -qx PONG
    then
        READY=1
        break
    fi

    sleep 1
done

if [[ "$READY" != 1 ]]; then
    docker logs --tail=50 "$CID"
    exit 1
fi

END_MS=$(date +%s%3N)

RESTORE_TIME_MS=$((END_MS - START_MS))

echo "[PASS] Restored Redis is ready."

echo "========== VERIFY RESTORED DATA =========="

KEY_COUNT=$(docker exec "$CID" redis-cli DBSIZE)

TYPE=$(docker exec "$CID" \
    redis-cli --raw TYPE "shop:cart:$CART_ID")

test "$TYPE" = hash

ACTUAL_QUANTITY=$(docker exec "$CID" \
    redis-cli --raw HGET "shop:cart:$CART_ID" 1)

test "$ACTUAL_QUANTITY" = "$EXPECTED_QUANTITY"

TTL=$(docker exec "$CID" \
    redis-cli TTL "shop:cart:$CART_ID")

test "$TTL" -gt 0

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
