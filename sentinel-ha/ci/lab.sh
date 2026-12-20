#!/usr/bin/env bash
set -euo pipefail
root=$PWD
live=${DEPLOY_DIR:?missing DEPLOY_DIR}
[[ "$live" = /*/sentinel-ha && -f "$live/.env" && -f "$live/compose.yaml" ]]
unset COMPOSE_FILE COMPOSE_PROJECT_NAME APP_IMAGE REDIS_PASSWORD GRAFANA_ADMIN_PASSWORD
if [[ $1 == validate ]]; then
    docker version --format '{{.Server.Version}}'
    docker compose version
    docker compose --env-file sentinel-ha/.env.example -f sentinel-ha/compose.yaml config -q
    docker compose -f "$live/compose.yaml" --env-file "$live/.env" config -q
    for script in sentinel-ha/scripts/*.sh sentinel-ha/ci/*.sh scripts/deploy-application.sh; do bash -n "$script"; done
    sh -n sentinel-ha/infrastructure/redis/start.sh
    python3 -m json.tool sentinel-ha/observability/grafana/dashboards/shop-redis-ha.json >/dev/null
    docker run --rm -i --pull never --network none --entrypoint /bin/sh prom/prometheus:v3.5.4 -c 'cat >/tmp/check.yml && /bin/promtool check rules /tmp/check.yml' <sentinel-ha/observability/prometheus/alert-rules.yml
    exit 0
fi
cd "$live"
cmp compose.yaml "$root/sentinel-ha/compose.yaml" || { echo "Live Compose differs from Git. Review before deploying."; exit 1; }
bash scripts/redis-ha.sh check
snapshot(){
    local service id
    for service in redis redis2 redis3 sentinel1 sentinel2 sentinel3; do
        id=$(docker compose ps -q "$service") || return 1
        docker inspect -f '{{.Name}} {{.Id}} {{.State.StartedAt}} {{.RestartCount}}' "$id" || return 1
    done
}
if [[ $1 == deploy ]]; then
    before=$(snapshot)
    (cd "$root"; bash scripts/deploy-application.sh)
    after=$(snapshot)
    [[ "$before" == "$after" ]] || { echo "Redis or Sentinel changed during deployment"; exit 1; }
    echo "[PASS] Redis and Sentinel containers unchanged"
    bash scripts/verify-lab.sh
    exit 0
fi
out="$root/ha-results"
mkdir -p "$out"
exec > >(tee "$out/job.log") 2>&1
tmp=$(mktemp -d "$live/.ha-ci.XXXXXXXX")
cart=''
cleanup(){
    if [[ -n "$cart" ]]; then curl -fsS -m 5 -X DELETE "$cart" >/dev/null || true; fi
    if [[ -d "$tmp/sentinel-ha/docs/testing/evidence" ]]; then
        cp -R "$tmp/sentinel-ha/docs/testing/evidence" "$out/" || true
    fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
# Docker binds must be visible to the host daemon at identical absolute paths.
work="$tmp/sentinel-ha"
mkdir -p "$work" "$tmp/load-tests"
cp -R "$root/sentinel-ha/scripts" "$work/"
cp "$root/load-tests/mixed.js" "$tmp/load-tests/"
cp compose.yaml "$work/"
ln -s "$live/.env" "$work/.env"
ln -s "$live/infrastructure" "$work/infrastructure"
ln -s "$live/observability" "$work/observability"
cd "$work"
case "$1" in
    failover) bash scripts/redis-ha.sh drill ;;
    load)
        export K6_IMAGE=redis-challenge-k6:1.0.0
        if ! docker image inspect "$K6_IMAGE" >/dev/null 2>&1; then
            export K6_IMAGE=grafana/k6:1.0.0
            docker image inspect "$K6_IMAGE" >/dev/null
        fi
        if ! command -v flock >/dev/null; then
            mkdir "$tmp/bin"
            printf '%s\n' '#!/bin/sh' 'exec python3 -c "import fcntl; fcntl.flock(9, fcntl.LOCK_EX | fcntl.LOCK_NB)"' > "$tmp/bin/flock"
            chmod +x "$tmp/bin/flock"
            export PATH="$tmp/bin:$PATH"
        fi
        bash scripts/test-redis-failover-under-load.sh --run ;;
    restore)
        key="ci-restore-${CI_JOB_ID:?}"
        cart="http://127.0.0.1:8081/api/carts/$key"
        curl -fsS -m 10 -X PUT -H 'Content-Type: application/json' -d '{"quantity":25}' "$cart/items/1"
        bash scripts/backup-redis.sh "$tmp/rdb"
        bash scripts/test-redis-restore.sh "$tmp/rdb" "$key" 25 ;;
    *) exit 2 ;;
esac
bash scripts/redis-ha.sh check
