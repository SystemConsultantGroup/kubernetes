# MySQL migration: applications first

**2026-12-22 — Database cutover deferred.** Move approved applications off
legacy Kubernetes while keeping their existing database destinations. Change
one thing at a time so an application rollback does not require moving data.
Keep the legacy MySQL host (E1S) intact. Do not expose new MySQL Services to
legacy Kubernetes just to bridge the migration.

This is a checkpoint, not a runbook or authorization to deploy. Use the
[MySQL platform guide](../argocd/platform/mysql/README.md) and
[cluster state](../state.yaml) for deployed configuration. The older
[database notes](DATABASE.md) and [rehearsal guide](DATABASE_MIGRATION_GUIDE.md)
are historical evidence, not the current sequence, topology, or backup plan.

## Next: Room Reservation

**ICC Haedong is live on the new cluster.** Room Reservation is the other
approved migration. Start with read-only inspection of its application source,
legacy Argo CD Applications, and [configuration repository](https://github.com/SystemConsultantGroup/room-reservation-config).
Use `main` in this Kubernetes repository, not the superseded local
`migration/icc-haedong` branch with its per-application TLS proposal.

The last inventory found four single-replica Deployments, no volumes, and no
readiness probes. Recheck `room-reservation-{be,fe}-{dev,prod}` through
`legacy-master` using remote context `kubernetes-admin@kubernetes`. Keep
`admin@scg` for the new cluster. The config revision was `a25c1155`, with
`overlays/{dev,prod}/{be,fe}`; it is not an application source revision.

| Legacy namespace | Frontend (3000) | API (8000) |
| --- | --- | --- |
| `reservation-dev` | `reservation-dev.scg.skku.ac.kr` | `api.reservation-dev.scg.skku.ac.kr` |
| `reservation-prod` | `semi.room.scg.skku.ac.kr` | `api.reservation.scg.skku.ac.kr` |

Resolve the two development hostnames versus the managed chart's single
[testing hostname](../argocd/charts/application/README.md#testing-and-preview-domains)
before implementing routing. Verify frontend build-time API URLs, NGINX path
rewrites, CORS, cookies, and any authentication redirects. No Room database
mapping, secret transfer, DNS grant, or deployment has been completed.

**No new application PVC without explicit approval.**
Kafka, Vaultwarden, Headscale, Prompt Battle, and Codex LB will not migrate.
Check dependencies before retiring them. Exclusion does not authorize deleting
resources or data; legacy Longhorn volumes use the `Delete` reclaim policy.

### Migration checks

1. Start from the live legacy Argo CD Application, not just the repository
   name. Match the running image digest to the application source commit,
   not the configuration commit. Verify image availability, non-root startup,
   readiness, and resource requests against the [managed application guide](../applications/README.md).
1. Room imports `reservation-secret` and `reservation-fe-secret` in each
   namespace. Obtain approval before inspecting or transferring values.
   Confirm database host, schema, TLS, source-address grants, and other
   dependencies per environment. Deliver configuration through the new
   Vault without putting values in Git or logs.
   Legacy Vault has one Longhorn replica; verify independent recovery before
   retiring it. Never give testing or preview code production credentials.
1. Check startup migrations, scheduled tasks, session state, and writable
   files before running two copies. Prevent competing writers and duplicate
   jobs. Validate the new deployment before switching traffic. A merge to
   `main` can start workloads even before DNS changes.
1. Since `2be99e5`, managed production hostnames under `scg.skku.ac.kr`
   automatically select Bindizr. Request [one exact challenge TXT grant](../argocd/platform/cert-manager/README.md#authorize-a-hostname)
   per new hostname on `platform-acme`. Do not create per-app keys or grant
   zone-wide TXT access. Existing Alumni names keep their dedicated solver.
1. Agree on downtime and rollback with the owner. Check DNS TTLs early.
   Verify certificate issuance and HTTPS before replacing address records.
   Stop legacy writers before opening new write routes. Record the verified
   application-to-schema mapping for the later database move.

## ICC Haedong cutover — 2026-12-22

- [Source PR #6](https://github.com/SystemConsultantGroup/ICC-haedong-seminar-reservation/pull/6)
  moved to non-root Node 24, removed sensitive logging, and replaced production
  schema synchronization with authentication. CI now publishes an image on
  `master` without changing either deployment. Use the [production lock](../applications/icc-haedong-seminar-reservation/instances/production.yaml)
  for the deployed source revision and digest.
- `3c6b5ab` staged only `GET /` through the Gateway. The new pod authenticated
  to legacy MySQL on SCC, the certificate issued through `platform-acme`, and
  the landing page matched legacy byte for byte. The route restriction did not
  block direct in-cluster access. Haedong's own grants from E2S remain unverified.
- Legacy config commit `8fec703` scaled the deployment to zero. After verifying
  no serving endpoints, `823d656` opened the full route. Five pages and two
  assets returned HTTPS 200. Bindizr A record 155 for `seminar.scg.skku.ac.kr`
  changed from `115.145.150.214` to `115.145.134.232` (TTL 3600). Authoritative,
  Cloudflare, and Google DNS agreed; both Argo CD Applications were healthy.
- **Owner acceptance pending:** sign-in, reCAPTCHA, and reservation creation
  were not exercised. No production write test was performed. Keep the legacy
  deployment stopped and retained. See [operations and rollback](../applications/icc-haedong-seminar-reservation/README.md).

## Open issues independent of the pilots

- **Alumni DNS:** Authoritative DNS returned both legacy and new addresses
  for `test.alumni.scg.skku.ac.kr` and `api.test.alumni.scg.skku.ac.kr`
  (TTL 3600). Legacy routes target `alumni-dev`; the [new deployment](../applications/alumni/README.md)
  uses production settings. Both had ready endpoints and certificates. Confirm
  ownership and each backend's data source before changing DNS. The non-test
  production names still pointed to legacy Kubernetes.
- **Alumni recovery:** Two R2 full backups succeeded on December 21–22, but
  the latest had no `latestRestorableTime`. The only observed binlog upload
  preceded the first full backup. Check the next nonempty upload, recovery
  timestamp, and gap metrics. Verify new `daily-r2` records lack the remote
  deletion finalizer and new Jobs have a 24-hour TTL and three retries.
  Keep inspection read-only until restore drills are explicitly approved.
  Do not create markers, copy credentials, or expire objects in the meantime.
  R2 protects database backups, not the application's separate MinIO uploads.

## Database checkpoint

| Cluster or source | Verified state and remaining work |
| --- | --- |
| Legacy MySQL on E1S | Still required. The owner reported an existing backup. Re-inventory live schemas and clients before planning cutover; the rehearsal dump is not authoritative. |
| `central` | Retired in `b0d98dc`. Both members contained only three rehearsal marker rows and no application accounts. PXC and HAProxy are paused, schedules removed, PITR disabled. Both claims and backup records were retained. Do not reuse or purge. |
| `alumni` | Dedicated PXC 8.4.8 on SCC and E2S. The new backend connects to `alumni-haproxy.mysql`. Keep it isolated; do not infer legacy production has migrated. |
| ICC Haedong | Application moved; `icc_haedong_reservation_prod` remains on `mysql-scg.scg.skku.ac.kr:3306`. No database cutover. |
| Bindizr | Already on new Kubernetes, but both replicas connected to legacy MySQL. Plan a separate `dns_prod` cutover to `internal`. Its Vault `DB_URL` feeds an ExternalSecret; the platform Deployment is outside Reloader's scope. Coordinate the rollout explicitly. |

## Resume MySQL after application migration

1. Reconcile schemas, grants, active and intermittent clients, and owners.
   Classify each database as internal, external, dedicated Alumni, or archive.
   The [access policy](DATABASE_ACCESS_POLICY.md) is a proposal, not deployed
   policy. Verify application-specific grants and network boundaries.
1. Provision fresh `internal` and `external` PXC clusters in `mysql`, not a
   renamed Central. Use private HAProxy Services, retained `local-data`, and
   separate private R2 buckets and scoped credentials per cluster. External
   describes ownership, not public access. Verify source and operator
   compatibility before selecting PXC and XtraBackup versions.
1. Rehearse from an empty target. The historical MySQL 8.0 rehearsal covered
   41 schemas, 551 tables, and 15,724,817 rows. It converted 34 MyISAM tables
   to InnoDB, added 13 invisible primary keys, and removed dump lock statements.
   Re-audit rather than assuming these counts. Keep strict mode enabled and
   test application behavior, including Keycloak/Liquibase where applicable.
1. Before cutover, verify independent full and point-in-time restores with
   approval. For the final import, freeze writers across all engines, capture
   a consistent source artifact including MyISAM, and checksum it before
   transforming a copy. Compare exact row counts and logical checksums, then
   verify grants, replication, TLS, and application behavior.
1. Switch clients while writes remain controlled. **After the first new
   target write, pointing clients back at the old database can lose data.**
   Require a reconciliation plan before any such reversal. Keep E1S read-only
   after cutover until post-cutover backups and independent restores pass.

## Only then: three-node quorum

Two PXC members cannot tolerate losing either node. Do not wipe E1S until all
clients have moved, recovery has been demonstrated, and hardware conversion
has separate approval. The [E1S patch](../patches/e1s.yaml) now uses `e1s.k8s`
but still needs real disk identifiers and storage configuration. E1S is not
in active cluster state. Verify independent placement, state transfer, quorum,
and backup health before removing temporary two-member safeguards.

SCC is currently `k8s` in Kubernetes. Defer renaming it to `scc.k8s` until
three-node quorum is stable. Treat that as a separate control-plane and storage
migration: existing local volumes and provisioner configuration refer to `k8s`.
