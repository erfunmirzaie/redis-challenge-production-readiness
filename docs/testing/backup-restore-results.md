# Redis Backup and Restore Validation

## Backup Strategy

Redis uses AOF persistence and a named Docker volume.

Independent RDB backups are created using redis-cli --rdb.
Backups are stored outside the Git repository with
restricted file permissions.

## Validation Results

| Test | Result |
|---|---|
| RDB validation | PASS |
| SHA-256 checksum | PASS |
| Isolated Redis startup | PASS |
| Restored keys | 2 |
| Expected cart quantity | 9 |
| Restored cart quantity | 9 |
| Remaining TTL | 86308 seconds |
| Observed restore startup time | 236ms |
| Original application smoke tests | PASS |

## Limitations

- Backups are stored locally and are not encrypted.
- Offsite backup storage is not implemented.
- Backup scheduling is not implemented.
- Full live environment restoration is not tested.
- Production RPO and RTO are not established.

The measured startup time is not the complete
application recovery time.

## Evidence

- evidence/backup-restore/restore-result.txt
