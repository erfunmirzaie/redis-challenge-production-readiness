# GitLab lab pipeline

Use a private project with a single trusted, protected Docker runner tagged redis-challenge-simple. Protect production-readiness-docker before pushing. Only this protected branch creates pipelines. The jobs have access to the host Docker socket. Restrict changes to trusted maintainers.

The existing runner requires host networking, the local CI and helper images, the Docker socket and the absolute DEPLOY_DIR mounted read-write at the same path. Use the deployed repository root for new labs. An existing live sentinel-ha directory with its original scripts and private .env also works. Keep it intact. The local Registry and GitLab must be reachable at localhost:5050 and localhost:8929. The runner must use the same Docker daemon for build and publish. Prepare k6 on the host before the load drill.

Validate, test, build and publish run automatically. deploy-application is a blocking manual job. It uses the original rolling script, then checks Redis and Sentinel identities and verifies the lab. Only failures within the original deployment script while rollback is armed trigger its rollback. Post-deployment verification failures require operator review. Infrastructure changes are never applied by this pipeline. A Compose difference blocks deployment.

Three optional manual jobs share the deployment lock. Failover and load deliberately stop the elected Redis primary. Run only on a disposable lab, with no concurrent host drills. Restore uses a short-lived test cart and an isolated Redis. Temporary RDB files stay out of artifacts. After a hard cancellation check the live containers and inspect leftover .ha-ci.* directories before cleanup. Check the individual manual job results even if the pipeline is green.

## Release review

1. Confirm the pipeline SHA on the protected branch. The workflow excludes feature branches and merge request pipelines. Validation checks Compose syntax, shell syntax, dashboard JSON and alert rules. Unit tests run in the Docker test target.
2. Build and publish share a daemon. The publisher checks the local image ID, pushes the SHA/pipeline tag, pulls by digest and compares image IDs again.
3. Run the blocking deployment manually. The script replaces `app` and then `app2`, checks both, runs smoke tests and persists the new tag in the live `.env`. Preserve the previous image until verification completes.
4. Inspect the optional manual jobs individually. The shared resource group serializes these jobs with deployment. It cannot stop someone running a local drill. Download `deployment.log` and `ha-results/` promptly. Artifact expiry is configured for seven days.

## Which files run?

[The CI wrapper](../../.gitlab/ci/lab.sh) compares the live Compose file with Git before deployment or drills. Drills copy scripts and tests from the job checkout into a temporary directory under the live root. They link the deployed environment, infrastructure and observability directories. A merged startup-script change still needs to reach the live mount. Check the running container's mount source and compare the file with the tested revision before attributing results to a patch.
