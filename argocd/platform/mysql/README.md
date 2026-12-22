# MySQL platform

This Argo CD Application owns the PXC database clusters in the `mysql`
namespace separately from the namespaced Percona operator. The operator watches
only this namespace. Add each cluster as a named manifest under
`manifests/clusters/` and include it from `manifests/kustomization.yaml`.

## Clusters

| Cluster | Purpose | PXC | XtraBackup | Service |
| --- | --- | --- | --- | --- |
| `central` | Migration target for the database historically called 신 통합DB | `8.0.45-36.1` | `8.0.35-35.1` | `central-haproxy.mysql` |
| `alumni` | New database for the alumni project | `8.4.8-8.1` | `8.4.0-5.1` | `alumni-haproxy.mysql` |

`central` is the target for the source historically called 신 통합DB. Whether
the separate 구 통합 DB will also be migrated remains undecided; if it is, give
that migration its own reviewed identity rather than overloading `central`.

The image versions and digests are pinned. Alumni uses the PXC 8.4 and
XtraBackup versions certified with Percona Operator 1.20.0. Automatic version
application is disabled so upgrades remain separate reviewed GitOps changes.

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

Both clusters currently run two PXC members and two HAProxy instances, with
required hostname anti-affinity placing one of each on `k8s` and `e2s`. Both
size-related unsafe flags remain required. This is a transitional topology, not
high availability: both PXC members are required for Galera quorum, so losing
either member makes that cluster unavailable. Do not perform member-failure or
unsupervised rollout tests.

The manifests retain CPU and memory requests but intentionally set no resource
limits for now. Add reviewed limits after measuring the real workloads. Each PXC
member requests a retained 200 GiB `local-data` claim and 16 GiB of memory with
a 12 GiB InnoDB buffer pool. The hostPath provisioner does not enforce the PVC
request as a filesystem quota, so monitor each data volume's actual use and
headroom.

`RollingUpdate` remains configured for this supervised two-member stage. After
three physical nodes and their storage are proven, scale each cluster to three,
restore `SmartUpdate`, and remove the unsafe flags only after strict placement,
SST, quorum, and readiness checks pass.

## Database and recovery settings

PXC strict mode, durable transaction-log settings, UTF-8 defaults, source
compatibility settings, and the `+09:00` timezone are explicit. DNS hostname
resolution is disabled to avoid Kubernetes reverse-lookup delays, so grants must
use `%` or address patterns instead of DNS hostnames.

Both clusters schedule daily full backups in the Operator's configured timezone
and collect binary logs every 60 seconds for point-in-time recovery (PITR).
A ready database does not imply working backups. MinIO is unavailable; do not
count historical backup records as recoverable without checking the objects.

New backup Jobs retry up to three times. Finished backup and restore Jobs and
all their pods expire after 24 hours, including failed attempts. Inspect Job
logs within that window. This TTL does not remove backup records or objects
and does not apply retroactively to existing Jobs.

### Alumni: Cloudflare R2

Prepare the bucket and credentials before deploying `alumni`. Argo CD
reconciles `main` automatically.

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

After a storage change, check that `mysql-alumni-r2` is Ready, request a fresh
full backup on `r2`, and verify it and the next scheduled backup reach
`Succeeded`. The new recovery window cannot bridge gaps in MinIO history.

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

`central` still targets `pxc-central` on MinIO at 02:00 using `mysql-backup-s3`.
Its backups and PITR remain unprotected while MinIO is unavailable. Do not
redirect it to the Alumni bucket or remove its credentials as part of the
Alumni migration.
