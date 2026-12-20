#!/bin/sh
set -eu
umask 077
cd /data
: "${REDIS_PASSWORD:?}"
seed=172.29.231.11
# Quote the password as a Redis double-quoted string without shell evaluation.
secret=$(printf %s "$REDIS_PASSWORD" | od -An -v -tx1 | awk '{for(i=1;i<=NF;i++)printf "\\x%s",$i}')
conf=/data/node.conf
if [ ! -f "$conf" ]; then
    {
        echo 'bind 0.0.0.0'
        echo 'dir /data'
        printf 'requirepass "%s"\n' "$secret"
        case "$1" in
            sentinel)
                cat <<CFG
port 26379
sentinel monitor shopmaster $seed 6379 2
sentinel auth-pass shopmaster "$secret"
sentinel down-after-milliseconds shopmaster 5000
sentinel failover-timeout shopmaster 60000
sentinel parallel-syncs shopmaster 1
CFG
                ;;
            seed|replica)
                cat <<CFG
port 6379
masterauth "$secret"
appendonly yes
appendfsync everysec
maxmemory 256mb
maxmemory-policy noeviction
min-replicas-to-write 1
min-replicas-max-lag 10
CFG
                ;;
            *) exit 2 ;;
        esac
    } > "$conf.tmp"
    mv "$conf.tmp" "$conf"
fi
if [ "$1" = sentinel ]; then
    exec docker-entrypoint.sh redis-server "$conf" --sentinel
fi
# Never start a data node from a stale on-disk role. Sentinel's persisted
# primary is also the bootstrap seed on a fresh lab. The Sentinels start
# independently, so the data nodes can wait for a majority on cold boot.
self=$(hostname -i)
case "$self" in
    172.29.231.11|172.29.231.12|172.29.231.13) ;;
    *) echo "[redis-start] Unexpected node IP: $self" >&2; exit 1 ;;
esac

sentinel_primary() {
    for sentinel in 172.29.231.21 172.29.231.22 172.29.231.23; do
        if reply=$(REDISCLI_AUTH="$REDIS_PASSWORD" timeout 2 redis-cli --raw \
            -h "$sentinel" -p 26379 SENTINEL GET-MASTER-ADDR-BY-NAME shopmaster 2>/dev/null); then
            printf '%s\n' "$reply" | tr -d '\r' | awk '
                NR == 1 { ip = $0 }
                NR == 2 { port = $0 }
                END {
                    if (NR == 2 && port == "6379" &&
                        (ip == "172.29.231.11" || ip == "172.29.231.12" || ip == "172.29.231.13"))
                        print ip
                }'
        fi
    done | sort | uniq -c | awk '$1 >= 2 { print $2 }'
}

echo "[redis-start] Waiting for Sentinel majority (node $self)"
while :; do
    primary=$(sentinel_primary)
    [ -n "$primary" ] && break
    sleep 2
done

# Rewrite only the role directive, retaining data, authentication and
# durability settings. An existing config may carry a previous role.
awk 'tolower($1) != "replicaof" && tolower($1) != "slaveof"' "$conf" > "$conf.role.tmp"
if [ "$self" = "$primary" ]; then
    echo "[redis-start] Starting as Sentinel-selected primary $self"
else
    printf 'replicaof %s 6379\n' "$primary" >> "$conf.role.tmp"
    echo "[redis-start] Starting $self as replica of $primary"
fi
mv "$conf.role.tmp" "$conf"

exec docker-entrypoint.sh redis-server "$conf"
