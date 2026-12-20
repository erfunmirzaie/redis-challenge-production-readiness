# Backup and isolated restore | cc43aff

The [backup script](../../scripts/backup/backup-redis.sh) resolves the current primary, requests BGSAVE and waits for a successful, newer snapshot. A temporary hard link pins the RDB during validation and export. The script checks Redis process identity and role, confirms the selected primary again and writes a SHA-256 manifest. This avoids opening a temporary replication connection for export. The earlier replication-based export was associated with an unexpected Sentinel replica entry.

The [restore test](../../tests/integration/test-redis-restore.sh) verifies the manifest, streams the file into a network-isolated Redis container and verifies the transferred bytes. It checks PONG, cart type, product 1 quantity and a positive TTL. See [reproduction steps](../runbooks/operations.md).

| Observation | CI job 74 | Before controlled restart |
|---|---:|---:|
| Cart | ci-restore-74 | cold-start-1797781611 |
| Primary at snapshot | redis | redis3 |
| RDB keys / already expired | 10 / 0 | 10 / 1 |
| Restored keys | 10 | 9 |
| Expected / observed quantity | 25 / 25 | 99 / 99 |
| Remaining TTL (seconds) | 86,393 | 86,360 |
| Observed startup (ms) | 1,883 | 1,732 |
| Network | none | none |
| Validation | PASS | PASS |

Expiration continues while a snapshot is offline. The expired key accounts for the second count difference. The test samples one cart and does not compare every key.

Timing begins before container creation and ends after the first observed PONG. It includes transfer and polling, excludes subsequent cart checks and does not measure application recovery. Before the timing fix, CI reported seconds as milliseconds. Discard those duration fields.

The test uses 256 MiB of temporary filesystem space and a 512 MiB container memory limit. Check capacity before testing larger backups. CI removes the temporary snapshot. Operators must arrange scheduling, encryption, retention and off-host copies separately.
