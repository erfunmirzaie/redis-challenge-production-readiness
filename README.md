# Shop Catalog | Redis Sentinel lab

This lab tests how a .NET 10 catalog and shopping cart behave when the Redis primary stops under load. Nginx distributes traffic between two application instances. Three Sentinels monitor three Redis nodes on a single Linux host.

**Last verified revision `cc43aff` · 20 December 2026.** During a five-minute drill with 50 virtual users, 73 of 20,348 HTTP requests failed (0.359%). The test observed a successful cart write and the original item 8.196 seconds after starting the stop procedure. Both replicas reconnected. See the [acceptance record](docs/testing/final-acceptance.md) for thresholds, evidence and limits.

## Start a fresh lab

Use Linux amd64 with Docker Engine, Compose v2 with `--wait` support, Bash, curl, OpenSSL and Python 3.8+. Reserve `172.29.231.0/24` and the loopback ports below. Run commands from the repository root. GitLab is optional.

**Existing deployment?** Follow the [migration guide](docs/runbooks/migration.md) first. Two copies of the repository share the same Compose project name, ports and volume names.

```bash
bash scripts/setup/bootstrap.sh
bash scripts/validation/redis-ha.sh primary
curl -fsS http://127.0.0.1:8081/api/products/1
```

Bootstrap creates a private `.env` if missing, builds the default application image if absent, pulls missing dependencies and verifies the stack. Keep the generated credentials with the volumes. A cached application tag is reused. Rebuild it explicitly after source changes. For offline use, preload all images including the built application. Keep port 8081 for the supplied drills.

| Local interface | What to check |
|---|---|
| [API readiness](http://127.0.0.1:8081/health/ready) | Redis PING succeeds. Verify writes separately with the cart smoke test. |
| [Grafana](http://127.0.0.1:3001/d/shop-redis-ha) | Sign in as `admin` with the private Grafana password. Review roles, links and memory. |
| [Prometheus](http://127.0.0.1:9091/targets) | Expect 13 healthy targets after discovery. |
| [Alertmanager](http://127.0.0.1:9094) | Inspect local alerts. No external notification destination is configured. |

## Verify an existing deployment

```bash
bash scripts/validation/redis-ha.sh check
bash scripts/validation/verify-lab.sh
```

The full check exercises a temporary cart. Expect 16 running services, a primary with two linked replicas, Sentinel quorum, three HTTP probes, three Sentinel TCP probes and passing API checks. Use the [incident runbook](docs/runbooks/README.md) if a check fails.

## Run a recovery exercise

Use an isolated lab and a verified backup. Stop concurrent deployments and other drills. The load drill stops the elected primary and can interrupt requests. Run the first command without `--run` to prepare k6 without stopping Redis. Local execution needs `flock`.

```bash
bash tests/performance/test-redis-failover-under-load.sh
bash tests/performance/test-redis-failover-under-load.sh --run
bash scripts/validation/verify-lab.sh
```

Inspect the run directory printed by the script. A passing threshold can include failed requests. Review write probes through rejoin. Keep raw logs, RDBs and credentials private.

## Repository guide

| Task | Guide |
|---|---|
| Explore endpoints or run .NET tests | [Application](docs/architecture/application.md) |
| Understand elections, write policy and failure domains | [Redis architecture](docs/architecture/redis-ha.md) |
| Back up, validate a restore or restart the stack | [Operations](docs/runbooks/operations.md) |
| Configure the runner and release an image | [GitLab setup](docs/ci-cd/setup.md) · [Pipeline and rollback](docs/ci-cd/pipeline.md) |
| Reproduce tests and interpret results | [Test guide](docs/testing/README.md) · [Failover evidence](docs/testing/sentinel-results.md) · [Restore evidence](docs/testing/backup-restore-results.md) |

A single host, Docker daemon and ingress remain shared failure points. The lab demonstrates process recovery with asynchronous replication. Host loss and production recovery objectives remain untested.
