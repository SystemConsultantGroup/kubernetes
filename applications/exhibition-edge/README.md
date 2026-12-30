# Exhibition Edge Proxy

Custom Kustomize application that fronts `exhibition-production` for:

- Wildcard subdomains under `*.exhibition.scg.sh` (TLS terminated at
  `gateway-system/public` with `exhibition-wildcard-tls`, then forwarded to
  `exhibition-frontend` with original `Host` and forwarding headers preserved).
- External custom domains under `*.skku.edu` and `*.skku.ac.kr` pointed to the
  cluster public IP via DNS A records (TLS passthrough from
  `gateway-system/public` to Caddy On-Demand TLS with ACME HTTP-01 over port
  80).

## Domain verification contract

Before issuing a certificate for an unknown SNI hostname, Caddy calls:

```text
GET http://exhibition-backend.exhibition-production.svc.cluster.local/internal/verify-domain?domain=<host>
```

`exhibition-backend` returns `200 OK` only when `<host>` is registered as a
`default_domain` or `custom_domain` in `exhibition_services`, and `404`
otherwise (including any request forwarded from the public Gateway).

## Storage and rollout

Issued ACME certificates and account keys are stored in the
`exhibition-edge-caddy-data` PVC (`local-data`, `ReadWriteOnce`). The
Deployment therefore runs with `replicas: 1` and `strategy.type: Recreate`.
