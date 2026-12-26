# Alumni platform access

`alumni-production` serves the production Alumni hostnames using the legacy
MySQL database (`mysql-scg.scg.skku.ac.kr:3306/skku_alumni`), the in-cluster
[Alumni storage](../alumni-storage/README.md) Redis instance, and the
Cloudflare R2 `skku-alumni-prod` bucket.

| Workload | HTTPS hostname |
| --- | --- |
| user | alumni.scg.skku.ac.kr |
| admin | admin.alumni.scg.skku.ac.kr |
| be | api.alumni.scg.skku.ac.kr |

## Application updates

The [backend configuration](meta.yaml) activates `prod` and uses
`Recreate`. Allow for downtime during backend updates. Keep the existing
authentication cookie names compatible across releases.

Set the frontend repository variable `PLATFORM_NEXT_PUBLIC_API_BASE_URL` to
`https://api.alumni.scg.skku.ac.kr`. Because `skku-alumni-frontend` is private,
rebuild both frontends via `workflow_dispatch` on `platform.yaml` and update
`user` and `admin` in the [production lock](instances/production.yaml).

## Backend credentials

Before startup, have an authorized maintainer set all eleven keys in Vault at
`kv/applications/alumni/production/be`:

- `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD`: the `skku_alumni` account on
  `mysql-scg.scg.skku.ac.kr:3306` (until the MySQL cutover to
  `alumni-haproxy.mysql`).
- `AUTH_JWT_SECRET`: the backend signing secret.
- `SPRING_DATA_REDIS_PASSWORD`: must match `REDIS_PASSWORD` for
  [Alumni storage](../alumni-storage/README.md).
- `MINIO_ENDPOINT`, `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`: the Cloudflare R2
  S3 endpoint and bucket-scoped credentials for `skku-alumni-prod`, not the
  database backup credentials.
- `FIREBASE_CREDENTIALS`: Firebase service account JSON for `skku-alumni-37619`.
- `MAIL_USERNAME`, `MAIL_PASSWORD`: SMTP credentials for `mail.scg.skku.ac.kr`.

## DNS and TLS

**DNS and platform owners:** coordinate ownership before changing any record.
A change may replace a legacy development endpoint. The public Gateway
terminates TLS for these routes; it does not forward them to the legacy cluster.

[Active ExternalDNS](../../argocd/platform/external-dns-scg.sh/values.yaml)
only manages `scg.sh`. The
[RFC2136 example](../../argocd/platform/external-dns-scg.skku.ac.kr/README.md)
is inactive. The DNS owner must point all three names at the public Gateway.
The [Gateway manifest](../../argocd/platform/gateway/gateway.yaml) currently
pins the target to `115.145.134.232`. Confirm it before registration:

```sh
kubectl --context admin@scg get gateway public -n gateway-system \
  -o jsonpath='{.metadata.annotations.external-dns\.alpha\.kubernetes\.io/target}{"\n"}'
```

A/AAAA records alone do not validate certificates. For `zerossl-bindizr`
DNS-01 updates, verify the narrowly scoped TSIG key, Vault secret and Vault
authentication role using the
[cert-manager procedure](../../argocd/platform/cert-manager/README.md#dns-01-through-bindizr).
Check listener, route and certificate status after reconciliation:

```sh
kubectl --context admin@scg get listenersets,httproutes,certificates -n alumni-production
kubectl --context admin@scg get certificateRequests,orders,challenges -n alumni-production
```

Pod readiness does not verify HTTPS. Once DNS resolves to the intended target,
Certificates are Ready and listeners and routes are accepted, verify member and
admin login, server-rendered member lists, password reset links and uploads.
