# Baseline Container and Failure Testing

> Historical run. See the [current acceptance record](final-acceptance.md) for the Sentinel deployment at `cc43aff`. Evidence paths below refer to operator files outside Git.

## Architecture

One application container and one persistent Redis container.

## Results

| Test | Result |
|------|--------|
| Docker image build | PASS |
| Unit tests | 17/17 PASS |
| Non-root application user | UID 1654 |
| Application liveness | HTTP 200 |
| Application readiness | HTTP 200 |
| Application container stopped | Connection refused |
| Cart after application restart | Preserved |
| Redis stopped - liveness | HTTP 200 |
| Redis stopped - readiness | HTTP 503 |
| Redis stopped - cart API | HTTP 503 |
| Redis container recreation | Recovery successful |
| Sampled cart quantity | Expected 5, actual 5 |
| Final smoke tests | PASS |

## Identified Failure Points

- Single application container.
- Single Redis instance.
- Single physical host.
- Local persistent storage.

Redis authentication, AOF persistence, restart policies
and resource limits improve recoverability but do not
provide high availability.

The persistence test used a controlled Redis shutdown
and container recreation while preserving the volume.

## Next Improvement

Deploy multiple application instances behind an Nginx
reverse proxy to remove the single application container
as a failure point.
