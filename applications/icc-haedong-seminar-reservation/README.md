# ICC Haedong Seminar Reservation

The [application repository](https://github.com/SystemConsultantGroup/ICC-haedong-seminar-reservation)
publishes a Docker Hub image on pushes to `master`. Update the source revision
and digest together in the [production lock](instances/production.yaml) using
the workflow summary. **Merging the lock deploys the application**, even when
DNS still points to the legacy cluster.

Keep one replica with `Recreate`. Sessions live in memory, so releases cause
brief downtime and users must sign in again. No persistent volume is required.

## Production prerequisites

- Supply `SESSION_SECRET`, `RECAPTCHA_PUBLIC_KEY`, `RECAPTCHA_PRIVATE_KEY`,
  `DB_HOST`, `DB_NAME`, `DB_USERNAME` (or `DB_USER`), and `DB_PASSWORD` through
  [Vault](../../argocd/platform/vault/README.md#managing-application-values) at
  `kv/applications/icc-haedong-seminar-reservation/production/web`. Preserve
  the existing MySQL destination and verify connectivity and grants from both
  nodes. The defaults are port 3306 and timezone `+09:00`; use `DB_PORT` and
  `DB_TIMEZONE` if needed. Serve the application at `/`.
- `seminar.scg.skku.ac.kr` automatically uses the shared Bindizr DNS-01
  solver. The [exact TXT grant](../../argocd/platform/cert-manager/README.md#authorize-a-hostname)
  for `_acme-challenge.seminar` must remain in place for renewal. Certificate
  issuance does not change the A record.

## First cutover

1. Stage only `GET /` on the new Gateway. Verify TLS and landing-page rendering
   with a local hostname override. Production startup authenticates to MySQL
   without synchronizing tables. Readiness alone does not verify the schema.
1. Stop the old deployment through legacy GitOps before enabling all routes.
   `Recreate` does not coordinate deployments across clusters. Verify the new
   routes and replace the A record rather than adding a second address.
1. Confirm sign-in, reCAPTCHA, and reservation flows with the application owner.
   For rollback, stop the new deployment through GitOps before restarting the
   old one, restore the previous address if changed, and allow for DNS caching.
