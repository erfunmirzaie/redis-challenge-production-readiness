# Operating the Sentinel lab

Run commands from the deployed root. The service names identify containers. Roles change after elections.

```mermaid
flowchart TD
  Client --> Nginx
  Nginx --> A[App 1]
  Nginx --> B[App 2]
  A & B -. discovery .-> S[Three Sentinels]
  A & B --> P[Current primary]
  S -. monitors .-> P
  P --> R1[Replica A]
  P --> R2[Replica B]
```

## Triage

    docker compose ps -a
    bash scripts/validation/redis-ha.sh primary
    bash scripts/validation/redis-ha.sh check
    docker compose logs --since=10m sentinel1 sentinel2 sentinel3
    bash scripts/validation/verify-lab.sh

The final command creates and removes a test cart. If a Sentinel is unavailable the full check can time out. Ask a reachable Sentinel directly.

    docker compose exec -T sentinel1 sh -c 'REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli -p 26379 SENTINEL CKQUORUM shopmaster'

With NOQUORUM preserve the running primary. Restore connectivity and start only the missing Sentinel services. Wait for quorum and two linked replicas before another drill. TCP probes only measure reachability. If Redis reports NOREPLICAS check replica links and lag before changing write safeguards.

## Backup and recovery

Record a known cart, product 1 quantity and expiry. Run the backup command in the repository README. Retain the directory containing dump.rdb and SHA256SUMS outside the host. The isolated test streams the snapshot into a 256 MiB temporary filesystem and checks its checksum, quantity and TTL. Expiry continues while the backup is offline. Size temporary storage and memory for larger snapshots. CI removes temporary backup data. Maintain independent scheduled backups.

For live data loss stop writers and preserve all current volumes. Restore into an isolated environment, verify data and expiry, reconcile any later writes and approve cutover before reconnecting clients. Never overwrite the active AOF volumes with an unverified RDB.

## Verify a backup and restart the existing stack

Use Bash in the deployed root. Keep the same shell for both blocks. Pause other drills and deployments. The first block creates a disposable cart and checks it on every node. The backup directory must be new. Keep a protected copy off-host before a disruptive exercise.

```bash
CART_ID="restart-$(date +%s)-$$"
BACKUP_DIR="$HOME/.local/share/redis-challenge-simple/backups/$CART_ID"
cart_url="http://127.0.0.1:8081/api/carts/$CART_ID"
check_cart() {
  curl -fsS --max-time 10 "$cart_url" |
    python3 -c 'import json,sys; items=json.load(sys.stdin)["items"]; sys.exit(0 if any(i["productId"]==1 and i["quantity"]==99 for i in items) else 1)' || return 1
  for node in redis redis2 redis3; do
    value=$(docker compose exec -T "$node" sh -ec '
      REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw HGET "$1" 1
    ' sh "shop:cart:$CART_ID") || return 1
    printf '%s quantity=%s\n' "$node" "$value"
    [[ "$value" == 99 ]] || return 1
  done
}
(
  set -euo pipefail
  bash scripts/validation/redis-ha.sh check
  curl -fsS --max-time 10 -X PUT -H 'Content-Type: application/json' \
    -d '{"quantity":99}' "$cart_url/items/1"
  sleep 2
  check_cart
  bash scripts/backup/backup-redis.sh "$BACKUP_DIR"
  (cd "$BACKUP_DIR" && sha256sum -c SHA256SUMS)
  bash tests/integration/test-redis-restore.sh "$BACKUP_DIR" "$CART_ID" 99
)
```

Proceed only after a successful isolated restore. The next block interrupts all 16 services. It keeps existing containers, image versions and named volumes. Record the original cart ID and primary. Never add a volume removal step.

```bash
(
  set -euo pipefail
  test -s "$BACKUP_DIR/SHA256SUMS"
  check_cart
  before=$(bash scripts/validation/redis-ha.sh primary)
  echo "Before $before, cart $CART_ID"
  since=$(date -u +%FT%TZ)
  docker compose stop
  docker compose ps -a
  sleep 30
  docker compose start
  bash scripts/validation/redis-ha.sh check
  after=$(bash scripts/validation/redis-ha.sh primary)
  echo "After $after"
  docker compose logs --since "$since" redis redis2 redis3 | grep -F '[redis-start]' || true
  bash scripts/validation/verify-lab.sh
  check_cart
  if [[ "$before" != "$after" ]]; then echo "Review Sentinel election logs before reopening traffic"; exit 1; fi
)
```

If interrupted after stopping services, inspect `docker compose ps -a` and start the existing stack with `docker compose start`. If nodes wait for a majority, check Sentinel logs, connectivity, credentials and retained volumes. Avoid forcing roles. If both replicas report up but data differs, keep writers blocked and investigate the snapshot and current primary. After successful verification, remove only the test cart with `curl -fsS -X DELETE "$cart_url"`.

## Host checks

Review `sysctl vm.overcommit_memory`, `free -h`, container limits and free space on the volume filesystem before snapshot or sync drills. The recorded host returned 0 and Redis logged an overcommit warning. No host tuning was confirmed. A kernel policy change affects every workload on the host. Review it with the host owner and verify memory headroom before applying it.

## GitLab

Prepare the server and runner from the repository root on the trusted Linux host.

    docker compose -f infrastructure/gitlab/server.compose.yaml up -d
    bash scripts/setup/prepare-runner-images.sh
    docker build -t redis-challenge-simple-ci:1.0.0 infrastructure/gitlab/ci
    docker compose -f infrastructure/gitlab/runner.compose.yaml up -d

Use localhost:8929 and registry localhost:5050. Create a private project and a protected project runner tagged redis-challenge-simple. Protect production-readiness-docker. Use Docker executor, host networking, if-not-present, concurrency 1, helper gitlab-runner-helper-local:x86_64-v19.6.3 and the CI image built above. Pass DEPLOY_DIR as the absolute live directory containing compose.yaml and .env. Mount that directory read-write at the identical path and bind the Docker socket. Restrict changes to trusted maintainers. Avoid printing tokens or .env.

Validate, test, build and publish run automatically. Confirm image digest and baseline health before manual deployment. Roll out app then app2. Check both image tags, APP_IMAGE, Redis identities, cart data and monitoring. For a lab rollback drill set ROLLBACK_DRILL=1 on the manual deployment and expect an intentional failure. Verify the previous release and rerun with 0. Review failed post-deployment checks manually. Run redis-restore, redis-failover and redis-load separately. Download artifacts within seven days.
