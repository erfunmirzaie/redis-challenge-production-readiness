# Moving an existing Sentinel lab

## Review without touching live files

The source archive identifies commit `faed4953b116a1e0869877d643f589b7616dfa1b`. Keep the running checkout on its original commit. Applying the patch there would remove tracked files used as bind mounts. An ignored root .env can also belong to a different deployment.

From the original clean refactor/repository-structure checkout, the commands below free the branch by detaching at the same commit, then check it out in a new sibling directory. Keep the original checkout detached and unchanged while it is serving the lab. If adding the worktree fails and the branch is still free, switch back to it before continuing.

```bash
(
  set -eu
  test "$(git branch --show-current)" = refactor/repository-structure
  test "$(git rev-parse HEAD)" = faed4953b116a1e0869877d643f589b7616dfa1b
  test -z "$(git status --porcelain)"
  patch="$HOME/Downloads/redis-ha-layout.patch"
  review="$(dirname "$(git rev-parse --show-toplevel)")/redis-ha-review"
  test -r "$patch"
  test ! -e "$review"
  git switch --detach HEAD
  git worktree add "$review" refactor/repository-structure
  git -C "$review" apply --check --index "$patch"
  git -C "$review" apply --index "$patch"
  git -C "$review" diff --cached --check
  git -C "$review" diff --cached --stat
)
```

In the review directory, validate without launching another stack.

```bash
docker compose --env-file .env.example config --quiet
for script in .gitlab/ci/*.sh scripts/*/*.sh tests/{integration,performance}/*.sh; do
  bash -n "$script" || exit 1
done
sh -n infrastructure/redis/start.sh
docker build --target test -t shop-catalog-layout-test .
```

Review staged files before committing. The protected-branch workflow skips refactor branches. A full pipeline requires the protected production-readiness-docker branch. Keep the original live directory and runner mapping for application-only deployments. Do not switch the original checkout to a refactored commit while its files are mounted.

## Optional infrastructure cutover during maintenance

1. Stop deployments, drills and writers. Record image tags, current primary, volumes and a known cart with expiry. Take a new verified off-host backup. Record the old absolute directory and runner configuration. Keep the old checkout available.
2. On the host, set OLD to the absolute live sentinel-ha directory and NEW to the absolute reviewed root. Compare the two Compose files with `cmp "$OLD/compose.yaml" "$NEW/compose.yaml"`. Compare infrastructure and monitoring against the deployed files. Resolve drift before proceeding. Require a clean destination without a private .env. Copy the current HA credentials and image with `install -m 600 "$OLD/.env" "$NEW/.env"` as the deployment owner. Never generate replacement credentials for existing volumes.
3. Validate Compose from NEW and confirm the same project, subnet, images and nine volumes. During the approved outage, run `docker compose down` from OLD without volume removal. From NEW run `docker compose up -d --pull never --wait --wait-timeout 180`. Never run both stacks concurrently.
4. Check the original volumes, role convergence, cart and TTL, then run `bash scripts/validation/verify-lab.sh`. Confirm bind sources via docker inspect. Update protected DEPLOY_DIR and the runner job mount together to NEW at the same absolute path. Verify the runner before reopening traffic.
5. If checks fail, keep writers blocked. Stop the new stack without removing volumes, restore the previous runner mapping and variable, then start OLD with its original .env and volumes. Run the old checks from OLD. Investigate any data mismatch before allowing writes. Retain the backup and both checkouts until acceptance.
