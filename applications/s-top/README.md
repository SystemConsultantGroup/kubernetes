# S-TOP

`s-top-production` serves `https://s-top.cs.skku.edu` with path-based routing:

| Path | Workload | Behavior |
| --- | --- | --- |
| `/v1` | `backend` | Prefix rewritten to `/` (`600s` request timeout for uploads) |
| `/` | `frontend` | Next.js standalone server on port `3000` |

## Backend credentials

Before activating workloads, have an authorized maintainer set all 18 required
keys in Vault at `kv/applications/s-top/production/backend`:

- Database: `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME`,
  `SPRING_DATASOURCE_PASSWORD`
- Email: `STOP_EMAIL`, `STOP_EMAIL_PASSWORD`, `ADMIN_EMAIL`
- Object storage: `MINIO_URL`, `MINIO_ACCESS`, `MINIO_SECRET`, `MINIO_BUCKET`
- Notion: `NOTION_SECRET`, `NOTION_DB_MODEL`, `NOTION_DB_DATASET`,
  `NOTION_DB_JOBINFO`
- Auth and redirects: `OAUTH_CLIENT_ID`, `OAUTH_REDIRECT_URI`,
  `WEB_REDIRECT_URI`, `JWT_SECRET`

## Delivery

Both source repositories publish GHCR images through the shared delivery
workflow on pushes to `main`:

- `frontend`: `ghcr.io/systemconsultantgroup/s-top-fe` (uses Actions Variables
  `NEXT_PUBLIC_API_ENDPOINT`, `NEXT_PUBLIC_GA_ID`, `NEXT_PUBLIC_KAKAO_CLIENT_ID`,
  `NEXT_PUBLIC_TOP_BANNER_TEXT`, and `NEXT_PUBLIC_TOP_BANNER_URL`)
- `backend`: `ghcr.io/systemconsultantgroup/s-top-be`

## DNS and TLS

`s-top.cs.skku.edu` terminates TLS on the public Gateway using
`zerossl-bindizr` through the public CNAME from
`_acme-challenge.s-top.cs.skku.edu` to `_acme-challenge.s-top.cs.scg.skku.ac.kr`.
Authorize `_acme-challenge.s-top.cs` on `platform-acme` in `scg.skku.ac.kr` and
verify the pre-issued Certificate is Ready before removing `s-top` from
`productionCertificatesOnly` in
[`argocd/charts/application/values.yaml`](../../argocd/charts/application/values.yaml).
