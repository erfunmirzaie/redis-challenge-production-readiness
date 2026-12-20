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
                if [ "$1" = replica ]; then echo "replicaof $seed 6379"; fi
                ;;
            *) exit 2 ;;
        esac
    } > "$conf.tmp"
    mv "$conf.tmp" "$conf"
fi
if [ "$1" = sentinel ]; then
    exec docker-entrypoint.sh redis-server "$conf" --sentinel
fi
exec docker-entrypoint.sh redis-server "$conf"
