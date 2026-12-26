# SCG Homepage

`scg-homepage-production` serves the SCG homepage (`scg.skku.ac.kr`) and its
NestJS API (`be.scg.skku.ac.kr`), backed by external MySQL
(`db.scg.skku.ac.kr:33306/pro_scg_new_2022_v2`) and Cloudflare R2
(`scg-homepage-prod` with public `r2.dev` delivery).

| Workload | HTTPS hostname |
| --- | --- |
| fe | `scg.skku.ac.kr` (`/seminar` redirects `308` to `https://seminar.scg.skku.ac.kr/`) |
| be | `be.scg.skku.ac.kr` |

## Backend credentials

Set all six keys in Vault at `kv/applications/scg-homepage/production/be`:

- `DB_USERNAME`, `DB_PASSWORD`: MySQL credentials for `pro_scg_new_2022_v2`.
- `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`: Cloudflare R2 bucket-scoped credentials
  for `scg-homepage-prod`.
- `SENTRY_DSN`: Sentry DSN.
- `ADMIN_SESSION_SECRET`: AdminJS session and cookie secret.

## Image updates

Both `SCG-new-2022` and `scg-2026-frontend` are private repositories.
`SCG-new-2022` publishes clean, secret-free images to
`ghcr.io/systemconsultantgroup/scg-homepage-be` and uploads a `platform-lock-be`
artifact on pushes to `main`. Update [instances/production.yaml](instances/production.yaml)
via pull request.
