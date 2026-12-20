#!/usr/bin/env bash
set -euo pipefail
umask 077

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
dest=${1:-"$HOME/.local/share/redis-challenge-simple/backups/$(date -u +%Y%m%dT%H%M%SZ)"}
[[ $dest == /* ]] || dest="$PWD/$dest"
cd "$root"
primary() { bash scripts/validation/redis-ha.sh primary </dev/null; }
node=$(primary)
echo "Backing up $node with BGSAVE"
mkdir -p -- "$(dirname "$dest")"
mkdir -- "$dest"
trap 'rm -f -- "$dest/dump.rdb.partial" "$dest/SHA256SUMS.partial"' EXIT

# Keep stdout binary-only. Use the existing Redis volume and never unlink its RDB.
docker compose exec -T "$node" sh -eu > "$dest/dump.rdb.partial" <<'REMOTE'
export REDISCLI_AUTH="${REDIS_PASSWORD:?}"
cli() { redis-cli -e --raw "$@"; }
fail() { echo "$*" >&2; exit 1; }
field() { awk -F: -v key="$1" '$1==key {sub(/\r$/, "", $2); print $2}'; }
run_id() { cli INFO server | field run_id; }
is_master() { [ "$(cli INFO replication | field role)" = master ]; }
is_master || fail "Not primary"
id=$(run_id)
[ -n "$id" ] || fail "No Redis run ID"
[ "$(cli CONFIG GET dir | tail -n 1)" = /data ] || fail "Expected Redis dir /data"
[ "$(cli CONFIG GET dbfilename | tail -n 1)" = dump.rdb ] || fail "Expected dump.rdb"
before=$(cli LASTSAVE)
# LASTSAVE has one-second resolution.
sleep 1
[ "$(cli BGSAVE)" = "Background saving started" ] || fail "BGSAVE rejected"
for attempt in $(seq 1 120); do
    info=$(cli INFO persistence)
    busy=$(printf '%s\n' "$info" | field rdb_bgsave_in_progress)
    case "$busy" in
        0) break ;;
        1) sleep 1 ;;
        *) fail "Cannot read BGSAVE state" ;;
    esac
done
[ "$busy" = 0 ] || fail "BGSAVE timed out"
[ "$(printf '%s\n' "$info" | field rdb_last_bgsave_status)" = ok ] || fail "BGSAVE failed"
[ "$(cli LASTSAVE)" -gt "$before" ] || fail "No fresh snapshot"
# Pin the exact file across Redis atomic snapshot replacements.
umask 077
tmp=$(mktemp -d /data/.backup.XXXXXXXX)
trap 'rm -f "$tmp/snapshot.rdb"; rmdir "$tmp"' EXIT
ln /data/dump.rdb "$tmp/snapshot.rdb"
redis-check-rdb "$tmp/snapshot.rdb" >&2
[ "$(run_id)" = "$id" ] && is_master || fail "Redis identity or role changed"
cat "$tmp/snapshot.rdb"
[ "$(run_id)" = "$id" ] && is_master || fail "Redis changed during export"
REMOTE

test -s "$dest/dump.rdb.partial"
[[ $(primary) == "$node" ]] || { echo "Primary changed" >&2; exit 1; }
(
    cd "$dest"
    mv dump.rdb.partial dump.rdb
    sha256sum dump.rdb > SHA256SUMS.partial
    sha256sum -c SHA256SUMS.partial
    mv SHA256SUMS.partial SHA256SUMS
)
echo "[PASS] Redis backup created."
echo "Backup directory: $dest"
