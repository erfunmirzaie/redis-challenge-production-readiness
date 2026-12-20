# Shop Catalog — Production Readiness

A production-like deployment of the existing .NET Shop Catalog
application using Docker Compose, Redis, Nginx, GitLab CI/CD,
Prometheus and Grafana.

The original application source code and tests remain unchanged.

Original project:
https://github.com/sr-mtg/redis_challenge

## Architecture

```mermaid
flowchart TD
    Client --> Nginx
    Nginx --> App1["Application 1"]
    Nginx --> App2["Application 2"]

    App1 --> Redis
    App2 --> Redis
    Redis --> Volume[("Persistent Volume")]

    App1 --> Prometheus
    App2 --> Prometheus
    Redis --> Exporter["Redis Exporter"]
    Exporter --> Prometheus

    Blackbox["Blackbox Exporter"] --> Nginx
    Blackbox --> Prometheus

    Prometheus --> Grafana
    Prometheus --> Alertmanager
```

## Technology Decisions

| Technology | Reason |
|---|---|
| Docker Compose | Simple, reproducible deployment |
| Nginx | Load balancing and passive upstream failure detection |
| Redis | Existing application dependency |
| Redis AOF | Improved data recoverability |
| GitLab CI/CD | Automated testing, building, publishing and deployment |
| Prometheus | Metrics collection and alert evaluation |
| Grafana | Application and infrastructure dashboards |
| Alertmanager | Alert management |
| Blackbox Exporter | Endpoint availability monitoring |
| Redis Exporter | Redis server metrics |
| k6 | Controlled performance and resilience testing |

Docker Compose was selected instead of Kubernetes to reduce
operational complexity for this application and deployment scope.

## Prerequisites

- Linux AMD64.
- Docker Engine and Docker Compose.
- Bash.
- Git.
- Curl.
- OpenSSL.
- Python 3.
- Access to required image and package repositories,
  or locally prepared images.

Available local ports:

- 8081: Application
- 3001: Grafana
- 9091: Prometheus
- 9094: Alertmanager
- 8929: GitLab (optional)
- 5050: GitLab Registry (optional)

The application and monitoring interfaces are bound to localhost.

## Quick Start

Clone this repository and checkout:

```bash
git checkout production-readiness-docker
```

From the repository root:

```bash
./scripts/bootstrap.sh
```

The bootstrap script creates credentials when necessary,
builds the application image, prepares required images,
starts the environment and validates its health.

Existing credentials and deployed image settings are preserved.

Do not commit the generated .env file.

## Access

| Component | Address |
|---|---|
| Application | http://localhost:8081 |
| Grafana | http://localhost:3001 |
| Prometheus | http://localhost:9091 |
| Alertmanager | http://localhost:9094 |

Grafana username is admin.

The generated password is stored in the local .env file.

## Environment Verification

```bash
./scripts/verify-lab.sh
docker compose ps
```

## Application Testing

```bash
./scripts/smoke-test.sh
```

Smoke tests cover:

- Liveness and readiness.
- Product retrieval.
- Missing product handling.
- Cart write.
- Cart data integrity.
- Cart cleanup.

## CI/CD

```mermaid
flowchart LR
    Git --> Test
    Test --> Build
    Build --> Publish
    Publish --> Registry
    Registry --> Deploy["Manual Deploy"]
    Deploy --> App1["Update App 1"]
    App1 --> Health["Health Checks"]
    Health --> App2["Update App 2"]
    App2 --> Smoke["Smoke Tests"]
    Health -. Failure .-> Rollback
    Smoke -. Failure .-> Rollback
```

The deployment process updates application replicas sequentially.
Failed validation triggers automatic rollback.

Setup instructions:

[GitLab CI/CD Setup](docs/ci-cd/setup.md)

## Failure Points and Mitigations

| Failure Point | Mitigation | Remaining Limitation |
|---|---|---|
| Application container | Two replicas behind Nginx | Shared host |
| Redis restart | AOF and persistent volume | Temporary unavailability |
| Redis data loss | Independent RDB backup | Local backups |
| Bad deployment | Health validation and rollback | Previous image must remain available |
| Application slowdown | Metrics and alerting | Threshold tuning required |
| Nginx failure | Restart policy | Single proxy |
| Physical host failure | Repeatable deployment | Single failure domain |

## Observability

Three Grafana dashboards are automatically provisioned:

- Application Overview.
- Redis Overview.
- Infrastructure and Availability.

Monitoring includes HTTP requests, latency, error rate,
Redis connectivity, cache performance, endpoint probes,
application process CPU and memory, and seven alert rules.

Application logs remain available through Docker CLI.

```bash
docker compose logs --tail=100 app app2 nginx redis
```

## Load Testing

Prepare the local k6 image if it is not already available:

```bash
./scripts/build-k6-image.sh
```

Execute tests:

```bash
./scripts/run-load-test.sh baseline
./scripts/run-load-test.sh load
./scripts/test-failover-under-load.sh
```

The failover test intentionally stops one application replica.
Run destructive or failure-injection tests only in the lab.

### Observed Results

| Metric | Baseline | Load | Failover |
|---|---:|---:|---:|
| Iterations/s | 10 | 50 | 30 |
| Duration | 30s | 60s | 90s |
| HTTP Requests | 424 | 4218 | 3803 |
| Requests/s | 14.13 | 70.30 | 42.25 |
| P95 Latency | 52.63ms | 1.89ms | 51.46ms |
| Failed Requests | 0 | 0 | 0 |
| Dropped Iterations | 0 | 0 | 0 |

All three tests passed their configured thresholds.

These results describe the tested local workloads, not maximum
system capacity or a guaranteed production SLA.

## Backup and Restore

```bash
./scripts/backup-redis.sh
```

Backups are stored outside the repository:

```text
~/.local/share/redis-challenge-simple/backups/
```

Isolated restoration is tested using:

```bash
./scripts/test-redis-restore.sh BACKUP_DIRECTORY CART_ID EXPECTED_QUANTITY
```

## Validation Evidence

| Area | Results |
|---|---|
| Baseline and persistence | [Report](docs/testing/baseline-results.md) |
| Application availability | [Report](docs/testing/application-ha-results.md) |
| Observability | [Report](docs/testing/observability-results.md) |
| Load testing | [Report](docs/testing/load-testing-results.md) |
| CI/CD and rollback | [Report](docs/testing/ci-cd-results.md) |
| Backup and restoration | [Report](docs/testing/backup-restore-results.md) |
| Deployment automation | [Report](docs/testing/automation-results.md) |

## Operational Runbook

[Incident Diagnosis and Recovery](docs/runbooks/README.md)

## Stop and Restart

Stop services while preserving containers and volumes:

```bash
docker compose stop
```

Restore the environment:

```bash
./scripts/bootstrap.sh
```

Never use docker compose down -v unless persistent data
deletion is explicitly intended.

## Repository Structure

```text
.
|-- src/                    Original application
|-- tests/                  Original unit tests
|-- infrastructure/         Nginx and GitLab setup
|-- observability/          Metrics, dashboards and alerts
|-- load-tests/             k6 workload
|-- scripts/                Automation and validation
|-- docs/                   Runbook, reports and evidence
|-- .gitlab-ci.yml          Delivery pipeline
|-- Dockerfile              Application image build
|-- compose.yaml            Application environment
`-- .env.example            Configuration template
```

## Known Limitations and Future Improvements

This is a validated single-host production-like lab,
not a fully distributed production environment.

| Current limitation | Future improvement |
|---|---|
| Single physical host | Independent hosts and failure domains |
| Single Redis instance | Redis Sentinel or managed Redis |
| Single Nginx instance | Redundant load balancers |
| Local persistent volumes | Resilient storage |
| Local unencrypted backups | Scheduled, encrypted offsite backups |
| Local HTTP endpoints | TLS and managed certificates |
| Docker socket shared with Runner | Isolated deployment runners |
| No external alert notifications | Email or incident-management integration |
| Docker CLI logs | Centralized log collection |
| Process-level resource metrics | Host and container resource monitoring |
| No container vulnerability gate | Automated security scanning |
| Short-duration performance tests | Soak and saturation testing |
| No full live restore exercise | Disaster recovery drill |
| No independent clean-host validation | End-to-end clean-host acceptance test |
| No formal SLA, RPO or RTO | Define and validate service objectives |

The implementation prioritizes simplicity, recoverability,
measurable behavior and operational understandability.

## Original Application Documentation

[Original Project README](docs/original-project.md)
