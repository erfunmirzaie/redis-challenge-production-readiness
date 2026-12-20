# Load Testing Results

> Historical run. See the [current acceptance record](final-acceptance.md) for the Sentinel deployment at `cc43aff`. Evidence paths below refer to operator files outside Git.

## Tool

k6 v1.0.0

## Workload

A constant-arrival-rate workload consisting of approximately:

- 80% product reads.
- 20% cart transactions.
- Cart write, read, data validation and cleanup.

## Acceptance Thresholds

- HTTP failure rate below 1%.
- P95 HTTP latency below 500ms.
- Successful checks above 99%.
- No dropped iterations.

## Results

| Metric | Baseline | Load | Failover |
|---|---:|---:|---:|
| Iterations per second | 10 | 50 | 30 |
| Duration | 30s | 60s | 90s |
| Completed iterations | 300 | 3000 | 2701 |
| HTTP requests | 424 | 4218 | 3803 |
| Requests per second | 14.13 | 70.30 | 42.25 |
| Average latency | 11.67ms | 2.43ms | 6.67ms |
| P95 latency | 52.63ms | 1.89ms | 51.46ms |
| Failed requests | 0 | 0 | 0 |
| Dropped iterations | 0 | 0 | 0 |
| Successful checks | 100% | 100% | 100% |
| Acceptance result | PASS | PASS | PASS |

## Failure Under Load

During the failover scenario:

- Application 1 was stopped for approximately 43 seconds.
- Application 2 continued serving requests.
- Functional smoke tests passed during the failure.
- All k6 acceptance thresholds passed.
- Application 1 recovered successfully.
- Final smoke tests passed.

Maximum HTTP latency reached approximately two seconds.
The exact cause was not established.

## Interpretation

All acceptance thresholds passed within the tested workload.

The lower latency in the second test may be influenced
by cache warming. A controlled comparison was not performed.

The tests do not establish maximum application capacity
or a production availability guarantee.

## Limitations

- Short-duration tests.
- Single physical host.
- Local network access.
- Limited product working set.
- No long-duration soak testing.
- No saturation or breaking-point test.
- Redis high availability is not implemented.

## Evidence

- evidence/load-testing/baseline-20261218T173247Z/
- evidence/load-testing/load-20261218T173333Z/
- evidence/load-testing/failover-20261218T173821Z/
- evidence/load-testing/failover-events-20261218T173820Z.txt
- evidence/load-testing/failover-resources-20261218T173820Z.txt
