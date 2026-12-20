#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
image=${K6_IMAGE:-redis-challenge-k6:1.0.0}
if ! docker image inspect "$image" >/dev/null 2>&1; then
  if [[ $image == redis-challenge-k6:1.0.0 ]]; then
    bash scripts/setup/build-k6-image.sh || image=grafana/k6:1.0.0
  fi
  docker image inspect "$image" >/dev/null 2>&1 || docker pull "$image"
fi
docker run --rm "$image" version
[[ ${1:-} == --run ]] || { echo 'Image ready. Use --run in the lab to stop the elected Redis primary.'; exit 0; }
exec 9>/tmp/shop-sentinel-load.lock
flock -n 9 || exit 1
[[ -r tests/performance/scenarios/mixed.js ]]
id="$(date -u +%Y%m%dT%H%M%SZ)-$$"
out="$PWD/docs/testing/evidence/redis-ha/$id"
mkdir -p "$out"
echo "Report directory: $out"
name="shop-k6-$id"
cart="http://127.0.0.1:8081/api/carts/ha-$id"
old='' stopped=0 load='' stats='' probe=''
# Use a monotonic clock for durations and UTC wall time only for event labels.
monotonic_ms() { python3 -c 'import time; print(time.monotonic_ns() // 1000000)'; }
utc_timestamp() { python3 -c 'from datetime import datetime, timezone; print(datetime.now(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z"))'; }
log(){ local stamp; stamp=$(utc_timestamp) || return; printf '%s %s\n' "$stamp" "$*" | tee -a "$out/events.log"; }
cleanup(){
  rc=$?
  set +e
  if ((stopped)); then docker compose start "$old" || echo "MANUAL RECOVERY: docker compose start $old"; fi
  for pid in "$stats" "$probe"; do [[ -z $pid ]] || kill "$pid" 2>/dev/null; done
  [[ -z $load ]] || docker stop -t 3 "$name" >/dev/null 2>&1
  curl -sS -m 5 -X DELETE "$cart" >/dev/null
  log "Exit $rc. Evidence: $out"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
ha(){ bash scripts/validation/redis-ha.sh "$@"; }
apps(){ docker inspect -f '{{.Id}} {{.State.StartedAt}} {{.RestartCount}} {{.State.Health.Status}}' $(docker compose ps -q app app2) | sort; }
put(){ [[ $(curl -s -m 2 -o /dev/null -w '%{http_code}' -X PUT -H 'Content-Type: application/json' -d "{\"quantity\":$1}" "$cart/items/$2") == 204 ]]; }
readcart(){ curl -fsS -m 4 "$cart" | python3 -c 'import json,sys; items={x["productId"]:x["quantity"] for x in json.load(sys.stdin)["items"]}; sys.exit(0 if items.get(1)==7 else 1)'; }
ha check
bash scripts/validation/smoke-test.sh
apps > "$out/apps.before"
[[ $(grep -c ' healthy$' "$out/apps.before") == 2 ]]
old=$(ha primary)
put 7 1
readcart
touch "$out/k6.log"
docker run --name "$name" --rm --network host --user "$(id -u):$(id -g)" \
  -v "$PWD/tests/performance/scenarios:/tests:ro" -v "$PWD/tests/performance/scenarios/ha-load.js:/ha.js:ro" \
  -v "$out:/results" -e RUN_ID="$id" -e HOME=/tmp "$image" run --no-usage-report --log-output=stdout --quiet /ha.js >"$out/k6.log" 2>&1 &
load=$!
alive(){ kill -0 "$load" 2>/dev/null || { tail -20 "$out/k6.log"; return 1; }; }
end=$((SECONDS+45))
until grep -q HA_PROGRESS "$out/k6.log"; do alive; ((SECONDS<end)); sleep 1; done
log "Load confirmed. Primary $old"
(while :; do date -u +%FT%TZ; docker stats --no-stream --format '{{.Name}} {{.CPUPerc}} {{.MemUsage}}' $(docker compose ps -q); sleep 8; done) >"$out/resources.log" 2>&1 &
stats=$!
sleep 110
alive
count=$(grep -c HA_PROGRESS "$out/k6.log")
sleep 10
alive
[[ $(grep -c HA_PROGRESS "$out/k6.log") -gt $count ]]
ha check
[[ $(ha primary) == "$old" ]]
readcart
for node in redis redis2 redis3; do
  [[ $(docker compose exec -T "$node" sh -c 'REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw HGET "$1" 1' sh "shop:cart:ha-$id") == 7 ]]
done
alive
log "Stopping $old"
start=$(monotonic_ms)
(while :; do
  if put 3 2; then result=204; else result=failed; fi
  now=$(monotonic_ms)
  echo "$((now-start)) $result"
  sleep 0.5
done) >"$out/write-probes.log" &
probe=$!
stopped=1
docker compose stop "$old"
end=$((SECONDS+100))
until new=$(ha primary 2>>"$out/poll.log") && [[ "$new" != "$old" ]]; do
  alive; ((SECONDS<end)); sleep 1
done
now=$(monotonic_ms)
elapsed=$((now-start))
log "Observed primary $new after ${elapsed}ms"
until put 3 2 && readcart; do alive; ((SECONDS<end)); sleep 1; done
now=$(monotonic_ms)
log "Confirmed API write and original cart item after $((now-start))ms"
alive
bash scripts/validation/smoke-test.sh
apps >"$out/apps.during"
diff "$out/apps.before" "$out/apps.during"
docker compose start "$old"
stopped=0
ha check
[[ $(ha primary) == "$new" ]]
log "Former primary rejoined"
status=0
wait "$load" || status=$?
load=''
kill "$probe" || true
probe=''
tail -35 "$out/k6.log"
readcart
apps >"$out/apps.after"
diff "$out/apps.before" "$out/apps.after"
ha check
bash scripts/validation/smoke-test.sh
log "Functional checks passed. k6 exit $status (99 indicates threshold failure)"
exit "$status"
