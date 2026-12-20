# GitLab CI/CD Setup

The pipeline uses a local GitLab server, Container Registry
and a dedicated Docker executor.

## 1. Prepare Application Environment

For a fresh host only. For an existing lab follow the [migration guide](../runbooks/migration.md) and retain the current runner mount.

```bash
./scripts/setup/bootstrap.sh
```

## 2. Start GitLab

Skip this step if a compatible GitLab instance already exists.

```bash
docker compose \
  -f infrastructure/gitlab/server.compose.yaml \
  up -d
```

GitLab:

http://localhost:8929

Registry:

localhost:5050

Wait for the GitLab service to become healthy.

## 3. Create Project

Use a private project. The example uses `root/redis-challenge`. Substitute your namespace and project path. The Compose project and runner tag remain `redis-challenge-simple`.

Do not initialize the repository with a README.

```bash
git remote add local-gitlab \
  http://localhost:8929/root/redis-challenge.git
```

## 4. Prepare Runner Images

```bash
./scripts/setup/prepare-runner-images.sh
```

## 5. Build CI Toolbox

```bash
docker build \
  --platform linux/amd64 \
  -t redis-challenge-simple-ci:1.0.0 \
  infrastructure/gitlab/ci
```

## 6. Register Project Runner

In GitLab, open:

Settings > CI/CD > Runners > New project runner

Configure:

- Tag: redis-challenge-simple
- Run untagged jobs: disabled
- Protected runner, concurrency 1. Protect production-readiness-docker before pushing.

Run the following command from the repository root and
enter the runner authentication token interactively.

```bash
docker compose \
  -f infrastructure/gitlab/runner.compose.yaml \
  run --rm runner register \
  --url http://localhost:8929 \
  --executor docker \
  --docker-image redis-challenge-simple-ci:1.0.0 \
  --docker-helper-image gitlab-runner-helper-local:x86_64-v19.6.3 \
  --docker-network-mode host \
  --docker-pull-policy if-not-present \
  --docker-privileged=false \
  --docker-volumes "/var/run/docker.sock:/var/run/docker.sock" \
  --docker-volumes "$PWD:$PWD" \
  --docker-volumes "/cache"
```

The repository must be mounted at the same absolute path
inside the CI job container and on the Docker host.

Never commit the runner authentication token.

## 7. Start Runner

```bash
docker compose \
  -f infrastructure/gitlab/runner.compose.yaml \
  up -d
```

```bash
docker exec redis-challenge-simple-runner gitlab-runner verify
```

## 8. Configure CI Variable

In GitLab:

Settings > CI/CD > Variables

Create:

| Variable | Value |
|---|---|
| DEPLOY_DIR | Absolute live directory containing compose.yaml and .env, mounted read-write at the identical path. Mark the variable protected. |

The application environment must already be running.

## 9. Execute Pipeline

For an existing project, merge reviewed changes through its usual approval process. Check the pipeline on the protected target branch. A local branch can lag behind its remote even when a detached checkout is current.

```bash
git status --short
git log -1 --oneline
# Initial publication to a new project only, after reviewing HEAD
git push local-gitlab HEAD:refs/heads/production-readiness-docker
```

Stages:

| Stage | Job |
|---|---|
| validate | validate-infrastructure |
| test | unit-test |
| build | build-image |
| publish | publish-image |
| deploy | deploy-application |
| drills | redis-failover, redis-load, redis-restore |

Deployment requires manual approval. Drills are optional and can disrupt service. Read the [pipeline guide](pipeline.md).

## 10. Controlled Rollback Drill

Create a new pipeline on the deployment branch.

When executing the manual deployment job, set:

ROLLBACK_DRILL=1

The deployment intentionally fails after updating and
validating the first application instance.

Automatic rollback must restore the previous release.

The job is expected to fail with exit code 1.

Use only in the local lab.

## Security Considerations

- The Runner is dedicated to a trusted project.
- Docker socket access grants extensive host privileges.
- Local GitLab and Registry endpoints use HTTP.
- Registry credentials are supplied by GitLab.
- Temporary Docker authentication configuration is removed.
- Application secrets remain in the local .env file.
- The previous deployment image must remain available
  for automatic rollback.
