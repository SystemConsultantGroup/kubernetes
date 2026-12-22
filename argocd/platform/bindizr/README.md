# Bindizr

Use the [web UI or API](#access) to manage DNS in
[Bindizr](https://github.com/kweonminsung/bindizr). For public DNS, query the
BIND 9 secondaries on port 53. Send external updates to the hidden primary on
port 5300. For managed DNS-01 challenges, use the
[cert-manager procedure](../cert-manager/README.md#authorize-a-hostname),
not the certbot grants below.

## What runs

| Workload | Role | Service |
| --- | --- | --- |
| `bindizr` Deployment (2) | HTTP API on 8000, DNS primary on 53, MySQL-backed | `bindizr-api`, `bindizr-dns`, `bindizr` (LoadBalancer :5300) |
| `bindizr-bind9` StatefulSet (2) | Authoritative secondaries fed by catalog zone AXFR/IXFR | `bindizr-bind9` (LoadBalancer), `bindizr-bind9-headless` |
| `bindizr-ui` Deployment (1) | Web UI; relays API calls to `bindizr-api` in-cluster | `bindizr-ui` |

Each BIND pod keeps its transferred zones on a retained 1 GiB `local-data`
volume, which pins the pod to its node; required anti-affinity places the two
replicas on different nodes. A starting bindizr pod registers the BIND pods as
secondaries by their headless names; a BIND pod that restarts may be refused
for about a minute until bindizr re-resolves its address.

## DNS entry point

Verify that E2S owns the [fixed secondary address](../../../patches/README.md#dns-server-address-on-e2s)
`115.145.172.17` and accepts TCP and UDP on port 53 before pointing the parent
zone's NS glue at the `bindizr-bind9` Service's `EXTERNAL-IP`. Cilium LB IPAM
assigns the same address to both DNS Services. Cilium distributes queries
across the BIND pods without L2 or BGP announcements. This is not a failover
address.

If the address changes, coordinate updates to the E2S patch, the
[IP pool](manifests/lb-ip-pool.yaml), the [BIND](values.yaml) and
[primary](manifests/bindizr-service.yaml) Service annotations, NS glue, and
external update and transfer clients.

## The primary's listener: dynamic updates and outside secondaries

Use `115.145.172.17:5300` (TCP or UDP) for RFC 2136 updates and TSIG-signed
AXFR/IXFR requests from external secondaries (`bindizr.dns.extraSecondaries`).
BIND on public port 53 refuses both. Inside the cluster, use
`bindizr-dns.bindizr.svc.cluster.local:53` for the primary.

Bindizr answers SOA queries only from registered secondaries or clients signing
with a TSIG key whose role has `zone:transfer` for the zone. Certbot's
`dns-rfc2136` plugin queries the update server for SOA, so it needs that grant
and signed queries (`dns_rfc2136_sign_query`, Certbot 2.6.0 or later). Protect
the secret shown by both `tsig-key create` and `tsig-key get`:

```bash
bindizr role create acme --description "certbot DNS-01"
bindizr role grant acme --zone scg.skku.ac.kr --actions zone:transfer
bindizr role grant acme --zone scg.skku.ac.kr \
    --actions record:read,record:create,record:delete --pattern "_acme-challenge" --types TXT
bindizr tsig-key create acme-key --role acme
```

```ini
dns_rfc2136_server = 115.145.172.17
dns_rfc2136_port = 5300
dns_rfc2136_name = acme-key
dns_rfc2136_secret = <base64 secret from tsig-key create>
dns_rfc2136_algorithm = HMAC-SHA256
dns_rfc2136_sign_query = true
```

Certbot accepts only an IP address as the server. One `_acme-challenge.<name>`
grant is needed per certificate name.

## Database

Set `DB_URL` at `kv/platform/bindizr` in Vault to
`mysql://<user>:<password>@mysql-scg.scg.skku.ac.kr:3306/dns_prod` with a
percent-encoded password. Never commit or print it. External Secrets syncs the
value to `bindizr/bindizr-db` for the Deployment's `BINDIZR_DATABASE_URL`.

The `bindizr` SecretStore uses ServiceAccount `bindizr-vault-auth` and Vault
role `bindizr`. Its [policy](../vault/policies/bindizr.hcl) limits KV reads
to that path. `k initialize vault` configures the role on a fresh Vault.

## Access

Create the admin account during setup at `https://dns.platform.scg.sh`.
The UI is public through `platform-https` and holds an API token. Its SQLite
file has no volume: a restart loses the account, token, and Bindizr URL and
returns the UI to setup.

The UI relays to `http://bindizr-api:8000`; the API has no public route.
Operators can use `kubectl -n bindizr port-forward svc/bindizr-api 8000` or
the CLI inside a Bindizr pod. All endpoints except `/health` and `/metrics`
require a bearer token. Protect the output when creating an admin token:

```bash
kubectl exec -n bindizr deploy/bindizr -- bindizr token create admin --role admin
```

## Pod security

The namespace enforces `baseline` (warning and auditing at `restricted`)
because the ISC BIND image runs `named` as root to bind port 53. The Bindizr
container itself satisfies `restricted`.
