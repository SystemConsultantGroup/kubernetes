# MySQL platform

Both Percona XtraDB Clusters (PXC) run in `mysql`. Use the HAProxy Services
below for client connections. Check [quorum](#topology-and-resources) before
maintenance and [recovery coverage](#database-and-recovery-settings) before
relying on backups.

## Clusters

| Cluster | Purpose | PXC | XtraBackup | Service |
| --- | --- | --- | --- | --- |
| [central](manifests/clusters/central.yaml) | Originally provisioned for 신 통합DB | `8.0.45-36.1` | `8.0.35-35.1` | `central-haproxy.mysql` |
| [alumni](manifests/clusters/alumni.yaml) | Dedicated Alumni database | `8.4.8-8.1` | `8.4.0-5.1` | `alumni-haproxy.mysql` |

Cluster names don't confirm migration status. Verify actual databases and
clients before any cutover. Do not reuse `central` for the separate 구 통합 DB.

To add a cluster, include its manifest in the [Kustomization](manifests/kustomization.yaml).
Verify storage, credentials, and backup readiness before merging. Images are
digest-pinned and automatic upgrades are disabled. Verify PXC and XtraBackup
compatibility with the [pinned operator](../percona-operator/README.md) before
upgrading.

## Credentials and lifecycle safety

Each cluster has a unique `spec.secretsName`. When its Secret is absent, the
operator creates it with generated credentials and manages the PXC system users.
Do not declaratively create the same Secret or let another controller compete
for its ownership. Never commit or print credential values, and use Percona's
supported password-rotation procedure rather than replacing the complete
Secret.

Every cluster CR carries both protections:

```yaml
argocd.argoproj.io/sync-options: Prune=false,Delete=false
```

Removing a manifest or deleting the Argo CD Application must not automatically
delete a database cluster. Decommissioning requires a separate reviewed
procedure that freezes clients, verifies recovery material, removes these
protections deliberately, and handles retained volumes explicitly.

## Topology and resources

**Losing either PXC member breaks Galera quorum and makes the cluster
unavailable.** Do not perform member-failure or unsupervised rollout tests.
Both clusters run two PXC members and two HAProxy instances. Required hostname
anti-affinity places one of each on `k8s` and `e2s`.

The manifests retain CPU and memory requests but intentionally set no resource
limits for now. Add reviewed limits after measuring the real workloads. Each PXC
member requests a retained 200 GiB `local-data` claim and 16 GiB of memory with
a 12 GiB InnoDB buffer pool. The hostPath provisioner does not enforce the PVC
request as a filesystem quota, so monitor each data volume's actual use and
headroom.

Keep `RollingUpdate` and both size-related unsafe flags for this supervised
two-member topology. Restoring `SmartUpdate` and removing those flags requires
three members on proven independent nodes and storage, with strict placement,
state snapshot transfer (SST), quorum, and readiness checks passing.

## Database and recovery settings

PXC strict mode, durable transaction-log settings, UTF-8 defaults, source
compatibility settings, and the `+09:00` timezone are explicit. DNS hostname
resolution is disabled to avoid Kubernetes reverse-lookup delays, so grants must
use `%` or address patterns instead of DNS hostnames.

**Database readiness does not prove recoverability.** Both clusters schedule
daily full backups in the Operator's timezone and attempt binary log uploads
every 60 seconds for point-in-time recovery (PITR):

- [Central: legacy MinIO](#central-legacy-minio) at 02:00. MinIO is unavailable;
  verify the objects before relying on historical backup records.
- [Alumni: Cloudflare R2](#alumni-cloudflare-r2) at 03:00. Verify the newest
  successful backup and its PITR window.

New backup Jobs retry up to three times. Finished backup and restore Jobs and
all their pods expire after 24 hours, including failed attempts. Inspect Job
logs within that window. This TTL does not remove backup records or objects
and does not apply retroactively to existing Jobs.

### Alumni: Cloudflare R2

Prepare the bucket and credentials before deploying `alumni`:

1. Use the private `pxc-alumni` bucket in the Cloudflare account from
   [`state.yaml`](../../../state.yaml). Reserve it for this cluster. The S3
   endpoint uses the account ID, path-style addressing and region `auto`.
1. Create an [R2 account token](https://developers.cloudflare.com/r2/api/tokens/)
   with **Object Read & Write** restricted to `pxc-alumni`. Do not use an
   account-wide administration token or a workstation key.
1. Add `ALUMNI_R2_ACCESS_KEY_ID` and `ALUMNI_R2_SECRET_ACCESS_KEY` to the
   existing Vault entry `kv/platform/mysql/s3`, preserving both `MINIO_*`
   properties. External Secrets maps only the R2 pair into `mysql-alumni-r2`
   in the `mysql` namespace.

After a storage change, check that the `mysql-alumni-r2` ExternalSecret is
Ready. Request a fresh full backup on `r2` and verify that both it and the next
scheduled backup reach `Succeeded`. The new recovery window cannot bridge gaps
in MinIO history.

**Check PITR on the newest successful R2 backup**, not a historical record.
The Operator resets the collector timeline after a full backup. Until it uploads
another nonempty binlog, `status.latestRestorableTime` can be absent. Compare
`pxc_binlog_collector_last_processing_timestamp` with
`pxc_binlog_collector_last_upload_timestamp` on the `alumni-pitr` Service's
`/metrics` endpoint. After writes, confirm the recovery timestamp advances and
there is no `BinlogGapDetected` condition. Before relying on recovery, prove a
full restore and a timestamp restore on a disposable cluster. The latter must
include an earlier marker and exclude a later one.

The `daily-r2` schedule retains the latest 30 successful **records**, not 30
days of objects. Failed and on-demand records are outside this count. Keep
this schedule name distinct from `daily-full`: the Operator groups records by
schedule name, not storage. Older records can carry a `percona.com/delete-backup`
finalizer that deletes remote data, even if a newer schedule disables deletion.
Do not delete those records as part of Job cleanup.

New `daily-r2` records disable remote deletion. R2 objects, including binlogs,
remain until separately expired. Before enabling lifecycle expiry, verify
that the oldest required full backup and all subsequent binlogs survive.
Do not apply a blanket [bucket lock](https://developers.cloudflare.com/r2/buckets/bucket-locks/)
to keys the collector needs to overwrite.

### Central: legacy MinIO

`central` targets `pxc-central` on MinIO using `mysql-backup-s3`.
Its backups and PITR remain unprotected while MinIO is unavailable. Do not
redirect it to the Alumni bucket or remove its credentials as part of the
Alumni migration.
