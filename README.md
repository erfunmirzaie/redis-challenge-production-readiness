# Shop Catalog · Redis Sentinel lab

Two .NET 10 replicas serve product and cart requests behind Nginx. Three Sentinels elect a primary from three Redis nodes. All 16 services share one Docker host. A host failure takes the entire lab offline.

**Already running the lab?** Read the [migration guide](docs/runbooks/migration.md) before changing files. Both layouts use the same Compose project, ports and volumes.

## Start a fresh lab

Use a clean Linux amd64 host with Docker Compose v2, Bash, curl, Python 3 and OpenSSL. Reserve the subnet `172.29.231.0/24`. Run commands from the repository root.

    bash scripts/setup/bootstrap.sh

Bootstrap generates credentials for a new lab, builds the original app from the repository root if needed, starts Compose and validates the stack. For offline use pre-stage all images including the app. The dashboard and 16 Prometheus rules are already provisioned. No monitoring installer is required.

- Application http://localhost:8081/health/ready
- Grafana http://localhost:3001/d/shop-redis-ha
- Prometheus http://localhost:9091/alerts
- Alertmanager http://localhost:9094

## Routine checks

    bash scripts/validation/verify-lab.sh
    bash scripts/validation/redis-ha.sh primary
    bash scripts/validation/redis-ha.sh check
    bash scripts/backup/backup-redis.sh

For restore verification use a known unexpired cart present at snapshot time. Supply the backup directory printed above, cart ID and quantity of product 1.

    bash tests/integration/test-redis-restore.sh "$BACKUP_DIR" "$CART_ID" "$QUANTITY"

## Disruptive drills

Only run one at a time in a dedicated lab. Take a verified backup and allow a temporary outage. The first command stops the elected primary. The second prepares k6. The third stops the elected primary after about two minutes of a five-minute, 50-VU mixed workload. The last checks the recovered stack.

    bash scripts/validation/redis-ha.sh drill
    bash tests/performance/test-redis-failover-under-load.sh
    bash tests/performance/test-redis-failover-under-load.sh --run
    bash scripts/validation/verify-lab.sh

Results go to docs/testing/evidence/redis-ha. Keep logs and snapshots private. If interrupted check docker compose ps -a and restart the stopped service. See the [historical HA results](docs/testing/sentinel-results.md) for measurements taken before this refactor.

## Repository guide

| Area | Purpose |
|---|---|
| `src/` and `tests/Shop.Catalog.Tests/` | [Application and API](docs/architecture/application.md). Run `dotnet test Shop.Catalog.slnx` with the .NET 10 SDK. |
| `infrastructure/` | [Redis topology](docs/architecture/redis-ha.md), Nginx and optional GitLab services |
| `observability/` | Prometheus rules, Blackbox probes, Alertmanager and Grafana dashboards |
| `scripts/` | Setup, deployment, backup and validation. See [operations](docs/runbooks/operations.md) and [incident recovery](docs/runbooks/README.md). |
| `tests/integration/` and `tests/performance/` | [Lab tests and reports](docs/testing/README.md) |
| `.gitlab/ci/` | [Runner setup](docs/ci-cd/setup.md) and [pipeline behavior](docs/ci-cd/pipeline.md) |

Keep the private `.env`, RDB files and raw test evidence outside Git. Store backups off-host.
