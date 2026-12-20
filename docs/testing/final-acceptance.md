# Acceptance record | 20 December 2026

**Passed for the exercised single-host scenarios at `cc43aff`.** The recorded deployment ran on the protected `production-readiness-docker` branch. The results below come from operator-provided CI logs and terminal output. Raw artifacts and private data are excluded from this repository.

| Exercise | Acceptance criterion | Observation |
|---|---|---|
| [Redis failover under load](sentinel-results.md) · job 73 | HTTP failures below 1%, checks above 99%, HTTP p95 below 500 ms | 0.359% failures, 96 failed checks with the check threshold satisfied, p95 9.06 ms. k6 exited 0. |
| Recovery · job 73 | New primary, retained cart item, successful write, former primary rejoins | `redis` to `redis3`. Both replicas linked, quorum OK and smoke tests passed. |
| [Isolated restore](backup-restore-results.md) · job 74 | Valid RDB and SHA-256, expected cart field and positive TTL | 10 keys, product 1 quantity 25, TTL 86,393 s. Container ready in 1.883 s. |
| Controlled full-stack restart | Original cart survives and roles converge without manual reassignment | 16 services stopped and returned. Primary remained `redis3`. API and all three nodes returned 99. |
| Monitoring and application after restart | Healthy targets, probes and cart CRUD | 13/13 targets, 3/3 HTTP probes, three Sentinel TCP probes and Redis connectivity checks passed. |

## Restart evidence

The operator created cart `cold-start-1797781611`, read quantity 99 from all three nodes and verified a separate backup. After `docker compose stop` and `docker compose start`, Sentinel selected 172.29.231.13. Both .11 and .12 started as replicas. The primary accepted connections at 15:48:57.331 UTC. Both replicas reported successful sync by 15:49:03.300 UTC. The original cart was read again without recreating it.

This procedure reused existing containers, credentials and volumes. It did not exercise a fresh install, host reboot, abrupt power loss, loss of Sentinel state or restoration into live volumes. No measured production RPO or RTO is available.

## Release review

Preserve the commit, job IDs, run ID and sanitized evidence before artifact expiry. Check manual jobs individually because drill failures are allowed. Review the [earlier rollout and rollback evidence](sentinel-results.md) separately. Earlier unit-test counts, alert drills and standalone benchmarks were not reverified by jobs 73 and 74. External alert delivery, rollback across different binaries and multi-host availability remain open.
