# MySQL platform

Connect to Alumni through `alumni-haproxy.mysql:3306`. Central is retired.
Check [quorum](#topology-and-resources) before
maintenance and [recovery coverage](#database-and-recovery-settings) before
relying on backups.

## Clusters

| Cluster | Purpose | PXC | XtraBackup | Service |
| --- | --- | --- | --- | --- |
| [alumni](manifests/clusters/alumni.yaml) | Dedicated Alumni database | `8.4.8-8.1` | `8.4.0-5.1` | `alumni-haproxy.mysql` |
| [central](manifests/clusters/central.yaml) | [Retired rehearsal](#central-legacy-minio) | `8.0.45-36.1` | `8.0.35-35.1` | No serving endpoints |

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
delete a database cluster. To retire one, verify its data and clients, stop
writes, and confirm recovery material for any data that must be preserved.
Set `spec.pause: true`, remove backup schedules, and disable PITR in Git.
Keep deletion protections in place. Permanent removal of the cluster or its
retained volumes requires separate approval.

## Topology and resources

**Losing either PXC member breaks Galera quorum and makes the cluster
unavailable.** Do not perform member-failure or unsupervised rollout tests.
Alumni runs two PXC members and two HAProxy instances. Required hostname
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

**Database readiness does not prove recoverability.** Alumni schedules a full
backup to [Cloudflare R2](#alumni-cloudflare-r2) daily at 03:00 in the
Operator's timezone and attempts binary log uploads every 60 seconds for
point-in-time recovery (PITR). Verify the newest backup and its PITR window.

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

Central served only a backup rehearsal at retirement. The paused cluster
retains its claims, system credentials, and backup records without running
PXC, HAProxy, scheduled backups, or PITR. Do not point applications at it.

Keep the `mysql-backup-s3` credential reference for historical `pxc-central`
backups. MinIO was unavailable at retirement; records do not prove that
objects are recoverable. Unpausing alone would not re-enable backups.
