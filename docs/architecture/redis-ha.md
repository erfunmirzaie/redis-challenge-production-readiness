# Shop Catalog Redis Sentinel

## New lab

Use a fresh Docker host with Compose v2, Linux amd64, Python 3, OpenSSL and curl. Ensure 172.29.231.0/24 is unused. Do not start a second copy with the same project name on an existing host. Run all commands from the repository root, which also serves as the Docker build context. Keep the original standalone stack stopped because both use the same project name.

```bash
bash scripts/setup/bootstrap.sh
bash scripts/validation/redis-ha.sh check
bash scripts/validation/redis-ha.sh primary
docker compose ps
```

Bootstrap generates a private .env. Keep it outside Git. To rebuild after source changes use a fresh image tag or rebuild shop-catalog-simple:ha-1 before bootstrap. Verification assumes the default host ports. Compose exposes no Redis ports.

## Existing standalone installation

1. Schedule downtime. Stop writers including both apps. Use the original backup script with the original stack. Verify the SHA256 and restore on an isolated instance. Copy the backup and deployment secrets off-host. Record the original volume name and image. Rotate credentials distributed in archives.
2. Run docker compose down using the old project without -v. Confirm the original redis-data volume still exists. Do not delete it. Keep the same Compose project name. Switch to the new repository root with its own bind mounts, set APP_IMAGE=shop-catalog-simple:ha-1 in the private .env and validate docker compose config --quiet. This migration assumes the original AOF-enabled data volume and five fresh volumes.
3. Build the new app and prepare images before opening traffic. Run bootstrap from the root with clients blocked. Verify known cart contents and TTL, check replication, and validate backup and restore again. A new empty volume can look healthy. Only then resume traffic. The GitLab rolling job updates apps only and cannot migrate infrastructure.
4. For rollback stop all writers and the HA stack, preserve all volumes, and restore the verified pre-change snapshot into an isolated standalone deployment before routing traffic. After receiving new writes, export from the current primary first and reconcile post-cutover changes. The seed can be stale.

## Operation

Redis .11, .12 and .13 each have an independent AOF volume. The original redis service starts as seed only on initial setup. The three Sentinels .21 through .23 monitor shopmaster with quorum 2. Clients use authenticated Sentinel discovery and connect directly to Redis. Both roles use REDIS_PASSWORD in this lab. Writable node.conf in each volume retains role changes. Protect the volumes, which contain credentials. Editing .env alone cannot rotate passwords. Do not remove individual volumes or bootstrap replacement nodes from the seed after a promotion. Recover from the verified current primary.

One replica must acknowledge replication within ten seconds for writes to continue. Losing both replicas blocks writes. Replication is asynchronous and acknowledged writes can be lost. Original readiness uses PING and may succeed while writes fail. Use the cart smoke test to verify writes. Liveness stays independent. The five-second detection threshold is only one part of recovery time.

### Disruptive drill on a disposable lab

```bash
bash scripts/validation/redis-ha.sh drill
bash scripts/backup/backup-redis.sh
docker compose logs --tail=80 sentinel1 sentinel2 sentinel3
```

The drill confirms replication of a temporary key, stops the elected primary, checks the promoted node and new writes, runs HTTP cart CRUD while the former primary is offline, then restarts it and checks synchronization. A brief outage is expected. If interrupted check docker compose ps -a and start the stopped service. Wait for convergence before repeating. The application and Redis load drills stop different services. See the [test guide](../testing/README.md).

### Review and limits

- The six processes share a host, disk and Docker daemon. For host HA place one data node and one Sentinel in each of three independent failure domains with routed addresses accessible to clients. This bridge configuration cannot span hosts. Nginx also remains a single ingress.
- Monitor all three exporters and TCP probes. TCP reachability does not prove quorum. Run the authenticated check for quorum and replication. Alertmanager currently has a local receiver with no notification destination.
- CartStore performs HSET and EXPIRE separately. A failure between them can leave a cart without its intended TTL. Consider an atomic server-side operation. Cache and carts share 256 MB with noeviction. Monitor memory and write errors. AOF and replication do not replace off-host backups.
- Restrict backend access. This lab uses a shared password without TLS. Review ACLs, encryption and secret rotation before production.

## How a returning node chooses its role

[The entrypoint](../../infrastructure/redis/start.sh) starts Sentinel independently. Fresh Sentinel volumes initially monitor 172.29.231.11. With retained volumes, the recorded primary can be any of the three data nodes.

1. Each data node checks its local address against the three fixed Compose IPs.
2. It asks all three Sentinels for the address of `shopmaster`. At least two responses must name the same known IP on port 6379. With no agreement, startup waits and retries.
3. Before Redis starts, the script removes stale replica directives from the persisted configuration. It sets `replicaof` on every node except the selected primary. This preserves the remaining settings.
4. Verify the actual roles, replica links and a cart write after startup. A server may answer PING before replicas finish syncing.

Matching address replies are a startup check. Stale Sentinel state or a partition can still produce an unsafe decision. Preserve all Sentinel volumes, verify any proposed seed against current data and keep writers stopped during ambiguous recovery. Never reset a majority of Sentinel volumes to force startup.

Nginx retries upstream connection errors and timeouts with up to two attempts. Its configured policy does not retry application HTTP 503 responses. With `Cache__FailOpen=false`, product requests can fail during Redis outages as well as cart writes. See [measured behavior](../testing/sentinel-results.md).
