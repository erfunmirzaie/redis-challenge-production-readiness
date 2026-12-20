# CI/CD Validation

> Historical run. See the [current acceptance record](final-acceptance.md) for the Sentinel deployment at `cc43aff`. Evidence paths below refer to operator files outside Git.

## Pipeline

- Test
- Build
- Publish
- Manual rolling deployment

## Components

- GitLab CE
- GitLab Runner 19.6.3
- Docker Executor
- GitLab Container Registry
- Custom CI Toolbox

## Normal Deployment

Pipeline 14 successfully deployed both application
instances using a commit-specific and pipeline-specific
container image tag.

The deployment updated application instances sequentially.

## Rollback Drill

Pipeline 15 attempted a new release.

After updating the first application instance and passing
health checks and smoke tests, a controlled validation
failure was injected.

The deployment script automatically restored the previous
release from pipeline 14.

The failed job returned exit code 1 as expected.

## Validation

| Test | Result |
|---|---|
| Unit tests | 17/17 PASS |
| Application image build | PASS |
| Registry authentication | PASS |
| Image publishing | PASS |
| Image integrity validation | PASS |
| Manual deployment | PASS |
| Rolling deployment | PASS |
| Controlled failure injection | PASS |
| Automatic rollback | PASS |
| Previous image restoration | PASS |
| Redis volume preservation | PASS |
| Infrastructure container preservation | PASS |
| Final smoke tests | PASS |

## Limitations

- Both rollback test releases were built from the same commit.
- The Runner shares the host Docker daemon.
- Pipeline stages depend on the same local Docker Engine.
- GitLab and the container registry use local HTTP endpoints.
- Deployment downtime was not continuously measured.
- Rollback depends on previous images remaining available.
- Infrastructure configuration changes are deployed separately.
- Independent production deployment hosts are not implemented.

## Evidence

- evidence/ci-cd/state-before-rollback.txt
- evidence/ci-cd/state-after-rollback.txt
- evidence/ci-cd/smoke-before-rollback.txt
- evidence/ci-cd/smoke-after-rollback.txt
