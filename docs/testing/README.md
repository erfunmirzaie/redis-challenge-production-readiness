# Test guide

Run commands from the deployed root of an isolated lab. The full verification writes and deletes a test cart. Confirm 16 running services, both replicas linked, Sentinel quorum, 13 healthy targets and three probes each for HTTP and Sentinel TCP.

| Command | Effect |
|---|---|
| `bash scripts/validation/verify-lab.sh` | Service, monitoring and API checks |
| `bash scripts/validation/smoke-test.sh` | Application requests and cart CRUD |
| `bash scripts/setup/build-k6-image.sh` | Download and verify k6, then build the local image |
| `bash tests/performance/run-load-test.sh baseline` | 10 iterations/s for 30 seconds. Use load for 50/s for 60 seconds. |
| `bash tests/integration/test-redis-restore.sh "$BACKUP_DIR" "$CART_ID" "$QUANTITY"` | Verify a snapshot in an isolated container |

## Disruptive drills

Take a verified backup, allow a temporary outage and run one drill at a time. Verify recovery after each drill. Check stopped containers if interrupted.

| Command | Failure injected |
|---|---|
| `bash tests/integration/test-app-ha.sh` | Application replica outage |
| `bash tests/integration/test-alerting.sh` | Application outage to check alert firing and resolution |
| `bash tests/performance/test-failover-under-load.sh` | Application outage during k6 traffic |
| `bash scripts/validation/redis-ha.sh drill` | Elected Redis primary outage |
| `bash tests/performance/test-redis-failover-under-load.sh --run` | Elected primary outage under k6 load. Omit --run to prepare the image. |

## Evidence and interpretation

Start with the [acceptance record](final-acceptance.md), [Sentinel timeline](sentinel-results.md) and [isolated restore results](backup-restore-results.md). The [operations guide](../runbooks/operations.md) describes the controlled restart. Other results files retain earlier experiments.

For Redis load tests, inspect `docs/testing/evidence/redis-ha/<run-id>/`. Compare `report.json` with `summary.json`, then align `events.log`, `write-probes.log`, `resources.log` and the three application snapshots. Probe offsets are milliseconds from the stop procedure. CI copies evidence under `ha-results/evidence/`. The restore record is `backup-restore/restore-result.txt` under the evidence root. Raw evidence is ignored by Git.

The [HA scenario](../../tests/performance/scenarios/ha-load.js) imports the HTTP, latency and check thresholds from [mixed.js](../../tests/performance/scenarios/mixed.js). It uses constant VUs and does not import the arrival-rate test's dropped-iteration threshold. Exit 99 means a threshold failed even if the final smoke tests pass.
