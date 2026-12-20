# Shop Catalog application

Product reads use cache-aside with a simulated origin. Carts live exclusively in Redis. For direct development use the .NET 10 SDK and a reachable Redis service. Unit tests run without an external Redis instance.

```bash
dotnet build
dotnet test
dotnet run --project src/Shop.Catalog
```

## HTTP endpoints

| Request | Behavior |
|---|---|
| `GET /api/products/{id}` | Product 1 through Origin:ProductCount |
| `GET /api/carts/{userId}` | Read cart |
| `PUT /api/carts/{userId}/items/{productId}` | Send `{"quantity":2}` |
| `DELETE /api/carts/{userId}` | Remove cart |
| `GET /health/live` | Process liveness |
| `GET /health/ready` | Dependency check, 503 on failure by default |
| `GET /metrics` | Prometheus exposition, configurable via App:MetricsPath |

JSON logs go to stdout. The application echoes or generates X-Correlation-ID and logs it under Scopes[].CorrelationId. Direct hosting, containers, Kubernetes, systemd, Windows Service and IIS are supported. Urls defaults to http://0.0.0.0:8080. SIGTERM initiates graceful shutdown.

## Application defaults

Compose overrides the standalone defaults. For Redis:ConnectionString use a single endpoint, comma-separated Cluster seeds (database 0), or Sentinel endpoints with `serviceName=shopmaster`. Override appsettings.json with environment variables such as `App__ShutdownTimeoutSeconds=60`. Keep passwords out of source control.

| Key | Default | Meaning |
|---|---|---|
| `Redis:ConnectionString` | `localhost:6379` | Endpoints separated by commas |
| `Redis:User` | empty | ACL user |
| `Redis:Password` | empty | Redis secret |
| `Redis:UseSsl` | `false` | TLS |
| `Redis:Database` | `0` | Database number |
| `Redis:KeyPrefix` | `shop:` | Key prefix |
| `Redis:ConnectTimeoutMs` | `5000` | Connect timeout |
| `Redis:CommandTimeoutMs` | `5000` | Command timeout |
| `Redis:ConnectRetry` | `3` | Connection retries |
| `Redis:KeepAliveSeconds` | `60` | Keepalive interval |
| `Redis:AbortOnConnectFail` | `false` | Fail startup if Redis is unavailable |
| `Redis:RequiredForReadiness` | `true` | When disabled, degraded readiness returns 200 |
| `Cache:ProductTtlSeconds` | `60` | Product lifetime |
| `Cache:FailOpen` | `false` | On Redis error, use origin when enabled or return 503 |
| `Origin:LatencyMs` | `50` | Simulated delay, reloadable |
| `Origin:MaxConcurrency` | `20` | Concurrent reads |
| `Origin:QueueTimeoutMs` | `2000` | Queue timeout before 503 |
| `Origin:ProductCount` | `10000` | Number of products |
| `Origin:DescriptionBytes` | `512` | Description size |
| `Cart:TtlHours` | `24` | Cart lifetime |

## Metrics

Alongside runtime metrics, http_request_duration_seconds and http_requests_received_total, the application exports the following series.

| Metric | Labels |
|---|---|
| `app_build_info` | `service`, `version` |
| `catalog_cache_requests_total` | `result`: hit, miss, error |
| `catalog_origin_requests_total` | `result`: ok, pool_timeout |
| `catalog_origin_in_flight` | |
| `catalog_origin_duration_seconds` | |
| `cart_operations_total` | `operation`, `result` |
| `redis_connected` | |
| `redis_nodes_known` | |
| `redis_nodes_connected` | |
| `redis_connection_events_total` | `event`: failed, restored |
| `redis_operation_duration_seconds` | `operation` |
| `redis_operation_errors_total` | `operation`, `error`: timeout, connection, oom, readonly, auth, server, cluster_down, other |
