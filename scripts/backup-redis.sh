#!/usr/bin/env bash

set -euo pipefail

umask 077

RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"

BACKUP_DIR="${1:-$HOME/.local/share/redis-challenge-simple/backups/$RUN_ID}"

REMOTE_RDB="/tmp/redis-backup-$RUN_ID.rdb"

mkdir -p "$(dirname "$BACKUP_DIR")"
mkdir "$BACKUP_DIR"

cleanup() {
    docker compose exec -T redis \
        rm -f "$REMOTE_RDB" >/dev/null 2>&1 || true
}

trap cleanup EXIT

echo "========== CREATE REDIS BACKUP =========="

docker compose exec -T redis sh -ec '
    export REDISCLI_AUTH="$REDIS_PASSWORD"
    redis-cli --rdb "$1"
' sh "$REMOTE_RDB"

echo "========== VALIDATE RDB =========="

docker compose exec -T redis \
    redis-check-rdb "$REMOTE_RDB"

echo "========== EXPORT BACKUP =========="

docker compose exec -T redis \
    cat "$REMOTE_RDB" \
    > "$BACKUP_DIR/dump.rdb.partial"

test -s "$BACKUP_DIR/dump.rdb.partial"

mv "$BACKUP_DIR/dump.rdb.partial" "$BACKUP_DIR/dump.rdb"

(
    cd "$BACKUP_DIR"
    sha256sum dump.rdb > SHA256SUMS
    sha256sum -c SHA256SUMS
)

echo "[PASS] Redis backup created."
echo "Backup directory: $BACKUP_DIR"
