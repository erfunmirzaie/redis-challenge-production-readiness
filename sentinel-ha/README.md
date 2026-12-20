# Shop Catalog | Redis Sentinel lab

Run from sentinel-ha on a clean Linux Docker host with Compose v2, curl, Python 3 and OpenSSL. Read REDIS-HA.md before migrating. Never launch both Compose files on the same host under the default project name. They share ports and storage. Keep the existing private .env when updating. For a running installation keep its current directory and bind mounts. Do not start a second copy.

    bash scripts/bootstrap.sh

Bootstrap generates credentials for a new lab, builds the original app from the parent directory if needed, starts Compose and validates the stack. For offline use pre-stage all images including the app. The dashboard and 16 Prometheus rules are already provisioned. No monitoring installer is required.

- Application http://localhost:8081/health/ready
- Grafana http://localhost:3001/d/shop-redis-ha
- Prometheus http://localhost:9091/alerts
- Alertmanager http://localhost:9094

## Routine checks

    bash scripts/verify-lab.sh
    bash scripts/redis-ha.sh primary
    bash scripts/redis-ha.sh check
    bash scripts/backup-redis.sh

For restore verification use a known unexpired cart present at snapshot time. Supply the backup directory printed above, cart ID and quantity of product 1.

    bash scripts/test-redis-restore.sh "$BACKUP_DIR" "$CART_ID" "$QUANTITY"

## Disruptive drills

Only run one at a time in a dedicated lab. Take a verified backup and allow a temporary outage. The first command stops the elected primary. The second prepares k6. The third stops the elected primary after about two minutes of a five-minute, 50-VU mixed workload. The last checks the recovered stack.

    bash scripts/redis-ha.sh drill
    bash scripts/test-redis-failover-under-load.sh
    bash scripts/test-redis-failover-under-load.sh --run
    bash scripts/verify-lab.sh

Results go to docs/testing/evidence/redis-ha. Keep logs and snapshots private. If interrupted check docker compose ps -a and restart the stopped service. See RESULTS.md for measured results. The root GitLab pipeline supports application deployment and HA drills. See [CI setup](ci/README.md) and [operating procedures](OPERATIONS.md).
