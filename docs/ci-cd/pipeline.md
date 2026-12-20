# GitLab lab pipeline

Use a private project with a single trusted, protected Docker runner tagged redis-challenge-simple. Protect production-readiness-docker before pushing. Only this protected branch creates pipelines. The jobs have access to the host Docker socket. Restrict changes to trusted maintainers.

The existing runner requires host networking, the local CI and helper images, the Docker socket and the absolute DEPLOY_DIR mounted read-write at the same path. Use the deployed repository root for new labs. An existing live sentinel-ha directory with its original scripts and private .env also works. Keep it intact. The local Registry and GitLab must be reachable at localhost:5050 and localhost:8929. The runner must use the same Docker daemon for build and publish. Prepare k6 on the host before the load drill.

Validate, test, build and publish run automatically. deploy-application is a blocking manual job. It uses the original rolling script, then checks Redis and Sentinel identities and verifies the lab. Only failures within the original deployment script while rollback is armed trigger its rollback. Post-deployment verification failures require operator review. Infrastructure changes are never applied by this pipeline. A Compose difference blocks deployment.

Three optional manual jobs share the deployment lock. Failover and load deliberately stop the elected Redis primary. Run only on a disposable lab, with no concurrent host drills. Restore uses a short-lived test cart and an isolated Redis. Temporary RDB files stay out of artifacts. After a hard cancellation check the live containers and inspect leftover .ha-ci.* directories before cleanup. Check the individual manual job results even if the pipeline is green.
