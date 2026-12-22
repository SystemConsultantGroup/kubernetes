# Alumni platform access

This is the existing production instance on the new cluster, using `alumni_prod`
and the `skku-alumni-prod` bucket. The `test` hostnames do not create an isolated
test database or migrate legacy production data.

| Workload | HTTPS hostname |
| --- | --- |
| user | test.alumni.scg.skku.ac.kr |
| admin | admin.test.alumni.scg.skku.ac.kr |
| be | api.test.alumni.scg.skku.ac.kr |

## Backend credentials

Before deploying, populate `kv/applications/alumni/production/be` in Vault.
The backend requires all eight keys:

- `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD`: use an application account on
  `alumni-haproxy.mysql:3306` with Flyway permissions scoped to `alumni_prod`.
- `AUTH_JWT_SECRET`: the backend signing secret.
- `SPRING_DATA_REDIS_PASSWORD`: must match `REDIS_PASSWORD` for
  [Alumni storage](../alumni-storage/README.md).
- `MINIO_ENDPOINT`, `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`: use the S3 API
  endpoint and the [upload account](../alumni-storage/README.md#upload-account),
  not the database backup credentials.

## Rollout order

1. Merge the backend platform-profile PR and wait for the backend image lock to
   update in `instances/production.yaml`.
1. Set the frontend repository variable `PLATFORM_NEXT_PUBLIC_API_BASE_URL` to
   `https://api.test.alumni.scg.skku.ac.kr`, rebuild the frontend through a main
   push, and wait for both frontend image locks to update. Manual bootstrap builds
   do not update an existing application's locks.
1. Merge this infrastructure change. The backend uses `prod,platform` with the
   existing authentication cookie names. Existing `prod` and `dev` profiles
   remain available for legacy CD.
1. Complete DNS and certificate validation, then test member/admin login, member
   lists rendered on the server, password reset links, and image uploads.

The chart creates three ListenerSets, HTTPRoutes, and Certificates. Each route
targets its corresponding Service on port 80. The Gateway terminates TLS and
does not forward requests to the legacy cluster.

## DNS and TLS

The DNS owner must register all three hostnames against the public Gateway.
The current repository pins its public DNS target to `115.145.134.232`; confirm
the live target before registering records:

```sh
kubectl --context admin@scg get gateway public -n gateway-system \
  -o jsonpath='{.metadata.annotations.external-dns\.alpha\.kubernetes\.io/target}{"\n"}'
```

ExternalDNS manages `scg.sh` only; it does not register these `scg.skku.ac.kr`
records. DNS edits may replace an existing legacy development endpoint, so
coordinate record ownership before changing them.

Certificates use the dedicated `zerossl-bindizr` ClusterIssuer and RFC2136 DNS-01
updates to the Bindizr primary. The DNS/platform owner must prepare the narrowly
scoped TSIG key, Vault secret, and Vault authentication role following the
[cert-manager procedure](../../argocd/platform/cert-manager/README.md#alumni-dns-01-through-bindizr).
A/AAAA records alone do not complete certificate validation. The shared
Cloudflare issuer continues to serve its existing domains.

Check readiness after reconciliation:

```sh
kubectl --context admin@scg get listenersets,httproutes,certificates -n alumni-production
kubectl --context admin@scg get certificateRequests,orders,challenges -n alumni-production
```

Proceed with HTTPS browser verification only after Certificates are Ready and
routes/listeners are accepted. A successful Pod startup does not verify DNS or
certificate issuance.
