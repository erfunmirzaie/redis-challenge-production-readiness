# Moving an existing Sentinel lab

## Review without touching live files

Use a separate checkout for review. The deployment path supplies live bind mounts, and a linked worktree depends on its original Git directory. Keep both paths intact while the deployment or runner uses them. Do not start a second Compose stack with the same project name.

For an independent review clone, run these commands from a checkout with the correct origin. Choose a new destination outside the live tree.

```bash
git clone --branch production-readiness-docker --single-branch "$(git remote get-url origin)" ../redis-ha-independent
cd ../redis-ha-independent
git rev-parse HEAD
```

Compare the resulting revision with the approved release. Do not print or share remote URLs containing credentials.

In the review directory, validate without launching another stack.

```bash
docker compose --env-file .env.example config --quiet
for script in .gitlab/ci/*.sh scripts/*/*.sh tests/{integration,performance}/*.sh; do
  bash -n "$script" || exit 1
done
sh -n infrastructure/redis/start.sh
docker build --target test -t shop-catalog-layout-test .
```

Review the differences before deployment. The protected-branch workflow skips refactor branches. A full pipeline requires the protected production-readiness-docker branch. Keep the original live directory and runner mapping for application-only deployments. Do not switch the original checkout to a refactored commit while its files are mounted.

## Optional infrastructure cutover during maintenance

1. Stop deployments, drills and writers. Record image tags, current primary, volumes and a known cart with expiry. Take a new verified off-host backup. Record the old absolute directory and runner configuration. Keep the old checkout available.
2. On the host, set OLD to the absolute live Compose directory and NEW to the absolute reviewed root. Compare the two Compose files with `cmp "$OLD/compose.yaml" "$NEW/compose.yaml"`. Compare infrastructure and monitoring against the deployed files. Resolve drift before proceeding. Require a clean destination without a private .env. Copy the current HA credentials and image with `install -m 600 "$OLD/.env" "$NEW/.env"` as the deployment owner. Never generate replacement credentials for existing volumes.
3. Validate Compose from NEW and confirm the same project, subnet, images and nine volumes. During the approved outage, run `docker compose down` from OLD without volume removal. From NEW run `docker compose up -d --pull never --wait --wait-timeout 180`. Never run both stacks concurrently.
4. Check the original volumes, role convergence, cart and TTL, then run `bash scripts/validation/verify-lab.sh`. Confirm bind sources via docker inspect. Update protected DEPLOY_DIR and the runner job mount together to NEW at the same absolute path. Verify the runner before reopening traffic.
5. If checks fail, keep writers blocked. Stop the new stack without removing volumes, restore the previous runner mapping and variable, then start OLD with its original .env and volumes. Run the old checks from OLD. Investigate any data mismatch before allowing writes. Retain the backup and both checkouts until acceptance.
