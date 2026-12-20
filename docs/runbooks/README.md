# Shop Catalog Operational Runbook

Execute commands from the repository root.

## 1. Initial Health Assessment

```bash
docker compose ps
./scripts/validation/verify-lab.sh
```

Check monitoring interfaces:

- Grafana: http://localhost:3001
- Prometheus: http://localhost:9091
- Alertmanager: http://localhost:9094

## 2. Application Replica Failure

### Symptoms

- ApplicationReplicaDown alert.
- One application container is unavailable.

### Diagnosis

```bash
docker compose ps -a
docker compose logs --tail=100 app
docker compose logs --tail=100 app2
```

### Recovery

Verify that the other replica is healthy before restarting
the affected application.

```bash
docker compose up -d --no-deps --pull never app
docker compose ps
./scripts/validation/smoke-test.sh
```

Use app2 instead of app when the second replica is affected.

### Recovery Criteria

- Both application containers are healthy.
- Smoke tests pass.
- The replica alert resolves.

## 3. Application Unavailable

### Diagnosis

```bash
curl -i --max-time 10 http://127.0.0.1:8081/health/live
curl -i --max-time 10 http://127.0.0.1:8081/health/ready

docker compose ps -a
docker compose logs --tail=100 nginx
docker compose logs --tail=100 app
docker compose logs --tail=100 app2
```

### Recovery

Restore the affected dependency or application container.
Validate Nginx configuration before restarting or reloading it.

```bash
docker compose exec -T nginx nginx -t
./scripts/validation/verify-lab.sh
```

## 4. Redis or Sentinel failure

Check RedisNodeUnavailable, RedisReplicationDegraded and SentinelEndpointDown alerts. Identify the elected primary before taking action.

```bash
docker compose ps -a
docker compose logs --tail=100 redis redis2 redis3 sentinel1 sentinel2 sentinel3
bash scripts/validation/redis-ha.sh primary
bash scripts/validation/redis-ha.sh check
```

If there is no majority, preserve the current data and restore Sentinel connectivity first. Do not assume the service named redis is primary. Follow [quorum and recovery procedures](operations.md). Confirm two linked replicas, quorum and a successful cart write before closing the incident.

## 5. High Latency and Error Rate

### Diagnosis

Review application and Redis Grafana dashboards.

Check:

- Request rate.
- P95 latency.
- HTTP 5xx ratio.
- Cache hit ratio.
- Redis connectivity.
- Application CPU and memory.

```bash
docker stats --no-stream $(docker compose ps -q)

docker compose logs --since=15m app app2 nginx redis redis2 redis3
```

Identify resource pressure or dependency failures before
changing resource limits or restarting containers.

## 6. Failed Deployment

The deployment script rolls back touched instances while rollback is armed. Later failures in the CI wrapper require operator review. See the [deployment boundaries](../ci-cd/pipeline.md).

Review the deployment.log artifact in GitLab.

```bash
docker compose ps
./scripts/deployment/capture-deployment-state.sh
./scripts/validation/smoke-test.sh
```

If automatic rollback fails, identify the previous verified
image from deployment history before performing a manual
rolling recovery.

Do not restart both application replicas simultaneously.

## 7. Backup and Restore

Create a Redis backup:

```bash
./scripts/backup/backup-redis.sh
```

Validate an existing backup:

```bash
./tests/integration/test-redis-restore.sh BACKUP_DIRECTORY CART_ID EXPECTED_QUANTITY
```

The restoration test uses an isolated Redis container.

Live data replacement requires an authorized recovery
procedure and a verified recovery point.

## 8. Monitoring Failure

```bash
docker compose ps
docker compose logs --tail=100 prometheus
docker compose logs --tail=100 grafana
docker compose logs --tail=100 alertmanager

docker compose exec -T prometheus \
  /bin/promtool check config /etc/prometheus/prometheus.yml
```

After diagnosing and correcting the issue, restart only
the affected monitoring component.

```bash
./scripts/validation/verify-lab.sh
```

## 9. Host Recovery

After Docker and the host network have recovered, confirm the original private .env, bind paths and all persistent volumes are present before starting the deployment.

```bash
docker compose ps -a
# Only when the original stopped containers are present
docker compose start
bash scripts/validation/redis-ha.sh check
bash scripts/validation/verify-lab.sh
```

Validate application connectivity and persistent storage.

All services share a single physical host.

## Important Restrictions

- Never use docker compose down -v during incident recovery.
- Do not delete persistent Redis data without authorization.
- Do not expose credentials in logs or Git.
- Avoid restarting unaffected services.
- Record incident symptoms, changes and recovery results.
