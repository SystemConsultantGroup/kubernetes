# Alumni storage

This custom application runs Redis in `alumni-storage` for
[Alumni production](../alumni/README.md). MySQL and MinIO are managed
separately. Deploying Redis does not change the legacy cluster.

## Redis credentials

Before startup, set `REDIS_PASSWORD` at
`kv/applications/alumni-storage/production/redis` in the Vault UI. Enter a new
strong random string without base64 encoding. Never reuse legacy or MySQL
backup credentials. The [ExternalSecret](vault.yaml) uses the `applications`
role. Redis cannot start without a nonempty password.

**Coordinate rotation** with the [backend](../alumni/README.md#backend-credentials).
`SPRING_DATA_REDIS_PASSWORD` must match. Reloader restarts Redis on Secret
changes; updating only one side causes authentication failures.

## Services and data

Connect to `redis.alumni-storage.svc.cluster.local:6379`. ClusterIP provides no
public endpoint but does not isolate callers inside the cluster. Authentication
is required and transport is plaintext.

[Redis](redis.yaml) runs one replica with AOF and a `256mb` `noeviction`
threshold. The `2Gi` node-local storage request is not a disk quota. There is
no replication or backup. The StatefulSet retains claims on deletion or
scale-down; **do not delete them during rollback**. Platform operators must
review recovery requirements and upstream support and security for the pinned
Redis 7.4.8-alpine image before relying on it in production.

## Upload account

Confirm with the MinIO operator that `skku-alumni-prod` exists before startup.
Keep it private; the backend serves uploads. Grant a dedicated user bucket existence
and list access plus object read, write and delete permissions **only for this
bucket**. Do not grant global bucket creation or use root credentials.

Store the S3 API URL and upload credentials with the
[backend credentials](../alumni/README.md#backend-credentials), not under
`alumni-storage`. Coordinate version retention, capacity and independent backups
with the MinIO operator. A new bucket does not migrate existing uploads.
