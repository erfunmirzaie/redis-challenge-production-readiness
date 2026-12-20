# Redis failover under load | 20 December 2026

## Final CI run

Job 73 at `cc43aff`, run `20261220T152626Z-324`, used k6 1.0.0 with 50 constant virtual users for five minutes. Each iteration chooses a product read (roughly 80%) or a cart transaction (roughly 20%) and sleeps one second. A cart transaction sends three requests and validates both the read status and body. Request counts and check counts therefore differ.

| CI job | Revision | Failed / total HTTP | Error rate | Failed checks | p95 / p99 (ms) | k6 |
|---|---|---:|---:|---:|---:|---|
| 57 | 7d130ac | 304 / 20,468 | 1.485% | 442 | 11.02 / 59.43 | Exit 99 |
| 65 | 7e7ce79 | 22 / 20,426 | 0.108% | 36 | 6.39 / 54.35 | Exit 0 |
| 73 | cc43aff | 73 / 20,348 | 0.359% | 96 | 9.06 / 57.80 | Exit 0 |

Job 57 failed the HTTP error and check thresholds. Nginx recorded 304 k6 responses with status 503. Application logs showed socket closures, timeouts and NOREPLICAS. The former primary accepted connections as master for about 10.75 seconds before demotion. These events support a stale-role hypothesis, although the destination of every failed write was not traced. Jobs 65 and 73 passed after [startup role reconciliation](../architecture/redis-ha.md). These observations do not isolate every source of run-to-run variation.

| Job 73 event (UTC) | Observation |
|---|---|
| 15:28:36.063 | Stop requested for redis |
| 15:28:44.207 | redis3 observed as primary after 8,083 ms |
| 15:28:44.308 | API write and original item verified after 8,196 ms |
| 15:28:54.768 | Former primary rejoined, about 18.705 s from the logged stop request |

The monotonic intervals include stop and polling overhead. UTC log lines are emitted separately. Earlier CI duration labels were unreliable because the image returned seconds for the millisecond date format. First successful verification does not establish uninterrupted writes. Inspect `write-probes.log` through rejoin. The probe samples individual requests and can miss short interruptions.

## Earlier operator runs

Evidence comes from the operator's terminal output for the original application image shop-catalog-simple:1.0.0, Redis 7.4.12 and k6 1.0.0. These runs precede repackaging. All services ran on one Docker host.

| Scenario | Observed outcome |
|---|---|
| Primary stopped | redis to redis3. Write confirmed within the 10 s polling measurement. Former primary rejoined. |
| Load run 20261220T065530Z-977759 | 50 VUs for 5 min. 20,326 HTTP requests, 20,250 successes, 76 failures (0.374%). 104 failed checks. p95 8.51 ms, p99 76.76 ms. All configured thresholds passed. |
| Recovery under load | redis3 to redis. New primary observed at 7.917 s. API write and original cart item confirmed at 7.974 s. A later write probe also failed at 21.808 s. No application restart detected. These timings do not establish continuous availability. |
| Isolated restore 20261220T070620Z | SHA256 valid, 2 keys, product 1 quantity 25, remaining TTL 86,335 s. Startup 465 ms for a 293-byte RDB. |
| One Sentinel offline | Two usable Sentinels. Read and write smoke tests passed. |
| Primary stopped with sentinel3 offline | sentinel2 led election. redis3 promoted. Quantity 50 retained. Former primary returned as replica. |
| Two Sentinels offline | CKQUORUM returned NOQUORUM. Existing application reads and writes passed. Two endpoint alerts and one majority alert fired. Quorum recovered and Prometheus subsequently showed no active alerts. External notification delivery was not tested. |
| Compose down and up without volume removal | Backup 20261220T072455Z selected redis3. Same primary and cart quantity 99 before and after recreation. Two linked replicas, quorum OK, 16 services running, 13/13 targets, 3/3 HTTP probes and smoke checks passed. |

Host failure, multi-host networking, disaster recovery at production data volume and zero data loss remain unverified. Historical tests in this folder cover the standalone environment.

### Earlier GitLab and follow-up drills

| Evidence | Outcome |
|---|---|
| First rollout | Both apps moved from b0d45067d5fd to 7281340fefe3. The six Redis and Sentinel container IDs and start times matched. Cart quantity 75 persisted. All 133 sampled readiness requests returned HTTP 200. This sampling does not guarantee uninterrupted API service. |
| Controlled rollback | Job 14 intentionally failed after replacing app. The old tag was restored and smoke tests passed. Both tags referenced the same digest, so rollback across different application binaries remains untested. |
| Restore | Job 17 validated a 587-byte RDB then lost its temporary container. The operator reported success after replacing the restore script. The original container exit cause is unknown. |
| Failover at 08:27 UTC | redis3 to redis2. First SDOWN to failover-end took 2.753 s. Two linked replicas, quorum and application checks passed after recovery. |
| Load drill at 08:33 UTC | First SDOWN 08:33:12.163, sentinel1 elected 08:33:12.344, redis promoted 08:33:13.319, failover ended 08:33:14.426. redis2 converted to replica 08:33:29.677. The 2.263 s interval excludes initial detection and API recovery. |
