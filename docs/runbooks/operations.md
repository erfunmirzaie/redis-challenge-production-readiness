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

## Planned recreation

Record the current primary and test cart, verify a fresh backup, and schedule downtime. Use docker compose down without volume removal, then docker compose up -d --wait --wait-timeout 180. Compare roles, cart and TTL. Run the full lab check. Never start the standalone root stack against the same volumes.

## GitLab

Prepare the server and runner from the repository root on the trusted Linux host.

    docker compose -f infrastructure/gitlab/server.compose.yaml up -d
    bash scripts/setup/prepare-runner-images.sh
    docker build -t redis-challenge-simple-ci:1.0.0 infrastructure/gitlab/ci
    docker compose -f infrastructure/gitlab/runner.compose.yaml up -d

Use localhost:8929 and registry localhost:5050. Create a private project and a protected project runner tagged redis-challenge-simple. Protect production-readiness-docker. Use Docker executor, host networking, if-not-present, concurrency 1, helper gitlab-runner-helper-local:x86_64-v19.6.3 and the CI image built above. Pass DEPLOY_DIR as the absolute live directory containing compose.yaml and .env. Mount that directory read-write at the identical path and bind the Docker socket. Restrict changes to trusted maintainers. Avoid printing tokens or .env.

Validate, test, build and publish run automatically. Confirm image digest and baseline health before manual deployment. Roll out app then app2. Check both image tags, APP_IMAGE, Redis identities, cart data and monitoring. For a lab rollback drill set ROLLBACK_DRILL=1 on the manual deployment and expect an intentional failure. Verify the previous release and rerun with 0. Review failed post-deployment checks manually. Run redis-restore, redis-failover and redis-load separately. Download artifacts within seven days.
