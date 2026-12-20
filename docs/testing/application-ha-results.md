# Application High Availability Test

> Historical run. See the [current acceptance record](final-acceptance.md) for the Sentinel deployment at `cc43aff`. Evidence paths below refer to operator files outside Git.

## Objective

Remove the single application container as a failure point
without modifying the application source code.

## Implementation

- Two application instances.
- Nginx reverse proxy with round-robin load balancing.
- Dynamic Docker DNS resolution.
- Passive upstream failure detection.
- Application readiness health checks.
- Shared Redis instance.

## Test Procedure

1. Generate continuous HTTP requests.
2. Stop the first application container.
3. Verify that the second application continues serving requests.
4. Execute functional smoke tests during the failure.
5. Restart the first application container.
6. Verify recovery and load balancing.

## Results

| Test | Result |
|---|---|
| Total HTTP requests | 37 |
| Successful requests | 37 |
| Failed requests | 0 |
| Observed availability | 100% |
| Smoke tests during failure | PASS |
| Application recovery | PASS |
| Final smoke tests | PASS |
| Load balancing after recovery | PASS |

## Limitations

- Nginx remains a single point of failure.
- Redis remains a single point of failure.
- All containers share one physical host.
- Nginx uses passive failure detection.
- Docker health checks do not automatically restart unhealthy containers.
- The observed availability is limited to this test window.
- Production availability and SLA are not established.

## Evidence

- evidence/application-ha.csv

## Reproduce

Run tests/integration/test-app-ha.sh from the repository root.
