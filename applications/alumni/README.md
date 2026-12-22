# Alumni platform access

**These `test` hostnames are for production.** `alumni-production`
uses `alumni_prod` and the `skku-alumni-prod` bucket. Changing DNS neither
isolates test data nor migrates legacy production data.

| Workload | HTTPS hostname |
| --- | --- |
| user | test.alumni.scg.skku.ac.kr |
| admin | admin.test.alumni.scg.skku.ac.kr |
| be | api.test.alumni.scg.skku.ac.kr |

## Application updates

The [backend configuration](meta.yaml) activates `prod,platform` and uses
`Recreate`. Allow for downtime during backend updates. Keep the existing
authentication cookie names compatible across releases.

Set the frontend repository variable `PLATFORM_NEXT_PUBLIC_API_BASE_URL` to
`https://api.test.alumni.scg.skku.ac.kr`. If it changes, rebuild both frontends
through a push to `main` and verify `user` and `admin` in the
[production lock](instances/production.yaml).

## Backend credentials

Before startup, have an authorized maintainer set all eight keys in Vault at
`kv/applications/alumni/production/be`:

- `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD`: use an application account on
  `alumni-haproxy.mysql:3306` with Flyway permissions scoped to `alumni_prod`.
- `AUTH_JWT_SECRET`: the backend signing secret.
- `SPRING_DATA_REDIS_PASSWORD`: must match `REDIS_PASSWORD` for
  [Alumni storage](../alumni-storage/README.md).
- `MINIO_ENDPOINT`, `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`: use the S3 API
  endpoint and the [upload account](../alumni-storage/README.md#upload-account),
  not the database backup credentials.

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
[cert-manager procedure](../../argocd/platform/cert-manager/README.md#alumni-dns-01-through-bindizr).
Check listener, route and certificate status after reconciliation:

```sh
kubectl --context admin@scg get listenersets,httproutes,certificates -n alumni-production
kubectl --context admin@scg get certificateRequests,orders,challenges -n alumni-production
```

Pod readiness does not verify HTTPS. Once DNS resolves to the intended target,
Certificates are Ready and listeners and routes are accepted, verify member and
admin login, server-rendered member lists, password reset links and uploads.
