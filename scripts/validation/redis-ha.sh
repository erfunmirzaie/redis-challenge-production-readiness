#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
cli() {
    local node=$1 port=6379
    shift
    [[ $node != sentinel* ]] || port=26379
    docker compose exec -T "$node" sh -ec 'export REDISCLI_AUTH="$REDIS_PASSWORD"; exec redis-cli --raw -p "$@"' sh "$port" "$@"
}
primary() {
    local s ip votes node
    votes=$(for s in sentinel{1..3}; do
        cli "$s" sentinel get-master-addr-by-name shopmaster 2>/dev/null | sed -n '1p' || true
    done | sort | uniq -c | awk '$1>=2 {print $2}')
    case "$votes" in
        172.29.231.11) node=redis ;;
        172.29.231.12) node=redis2 ;;
        172.29.231.13) node=redis3 ;;
        *) echo "No Sentinel majority for a known node" >&2; return 1 ;;
    esac
    [[ $(cli "$node" role | sed -n '1p') == master ]] || return 1
    echo "$node"
}
check() {
    local n p info
    p=$(primary) || return 1
    for n in sentinel{1..3}; do
        cli "$n" sentinel ckquorum shopmaster | grep -q '^OK' || return 1
    done
    cli "$p" info replication | tr -d '\r' | grep -qx connected_slaves:2 || return 1
    for n in redis redis2 redis3; do
        [[ $n != "$p" ]] || continue
        info=$(cli "$n" info replication | tr -d '\r') || return 1
        grep -qx master_link_status:up <<<"$info" || return 1
    done
    echo "[PASS] primary=$p, two linked replicas, quorum OK"
}
retry() {
    local end=$((SECONDS+120))
    until "$@"; do
        (( SECONDS < end )) || { echo "Timed out: $*" >&2; return 1; }
        sleep 2
    done
}
case ${1:-check} in
    primary) primary ;;
    check) retry check ;;
    drill)
        retry check
        old=$(primary)
        key="ha:drill:$(date +%s):$$"
        [[ $(cli "$old" set "$key" before EX 600) == OK ]]
        synced() { [[ $(cli "$1" get "$key") == before ]]; }
        for node in redis redis2 redis3; do retry synced "$node"; done
        restore() { docker compose start "$old"; }
        trap restore EXIT
        trap 'exit 130' INT TERM
        start=$SECONDS
        docker compose stop "$old"
        promoted() {
            new=$(primary) || return 1
            [[ $new != "$old" ]] && synced "$new" &&
                [[ $(cli "$new" set "$key" after EX 600) == OK ]]
        }
        retry promoted
        echo "[PASS] $old -> $new in $((SECONDS-start))s including stop and polling"
        ready() { curl -fsS --max-time 4 "${BASE_URL:-http://127.0.0.1:8081}/health/ready" >/dev/null; }
        retry ready
        bash scripts/validation/smoke-test.sh
        restore
        trap - EXIT INT TERM
        retry check
        [[ $(primary) == "$new" && $(cli "$old" get "$key") == after ]]
        cli "$new" del "$key" >/dev/null
        echo '[PASS] Former primary rejoined and replicated the new write'
        ;;
    *) echo "Usage: $0 check|primary|drill" >&2; exit 2 ;;
esac
