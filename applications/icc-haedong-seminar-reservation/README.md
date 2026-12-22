# ICC Haedong Seminar Reservation

The [application repository](https://github.com/SystemConsultantGroup/ICC-haedong-seminar-reservation)
publishes a Docker Hub image on pushes to `master`. Update the source revision
and digest together in the [production lock](instances/production.yaml) using
the workflow summary. **Merging the lock deploys the application.**

Keep one replica with `Recreate`. Sessions live in memory, so releases cause
brief downtime and users must sign in again. No persistent volume is required.

## Production prerequisites

- Supply `SESSION_SECRET`, `RECAPTCHA_PUBLIC_KEY`, `RECAPTCHA_PRIVATE_KEY`,
  `DB_HOST`, `DB_NAME`, `DB_USERNAME` (or `DB_USER`), and `DB_PASSWORD` through
  [Vault](../../argocd/platform/vault/README.md#managing-application-values) at
  `kv/applications/icc-haedong-seminar-reservation/production/web`.
- The application still uses `icc_haedong_reservation_prod` on
  `mysql-scg.scg.skku.ac.kr:3306`. Keep the database reachable from both
  nodes. Production startup authenticates without synchronizing tables.
- `seminar.scg.skku.ac.kr` automatically uses the shared Bindizr DNS-01
  solver. The [exact TXT grant](../../argocd/platform/cert-manager/README.md#authorize-a-hostname)
  for `_acme-challenge.seminar` must remain in place for renewal. Certificate
  issuance does not change the A record.

## Verification and rollback

Check HTTPS at `https://seminar.scg.skku.ac.kr/` and confirm sign-in,
reCAPTCHA, and reservation flows with the application owner. TCP readiness
alone does not verify the schema or application behavior.

For a release rollback, revert the production lock in Git. For a return to
legacy Kubernetes, stop the new workload through GitOps before restoring the
[legacy deployment](https://github.com/SystemConsultantGroup/ICC-haedong-seminar-reservation-config)
and replacing the A record. `Recreate` does not coordinate across clusters.
Allow for cached addresses and never publish both endpoints together.
