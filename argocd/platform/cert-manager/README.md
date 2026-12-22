# cert-manager

Managed production domains get a Certificate per hostname from the application
chart unless marked `external: true`. The default issuer is `zerossl-cloudflare`.
For alumni domains, [prepare Bindizr access](#alumni-dns-01-through-bindizr)
before requesting a certificate.

## Issuance

`k install argocd` creates `cert-manager/cloudflare-api-token` and
`cert-manager/zerossl-eab` before reconciliation. `zerossl-cloudflare` uses
these for DNS-01 and ZeroSSL account registration. The public Gateway uses
two wildcard TLS Secrets in `gateway-system`:

| Secret | Names covered |
| --- | --- |
| `platform-wildcard-tls` | `*.platform.scg.sh` |
| `application-wildcards-tls` | `*.testing.scg.sh`, `*.preview.scg.sh` |

## Alumni DNS-01 through Bindizr

[Alumni workloads](../../../applications/alumni/meta.yaml) select
`http.certificateIssuer: zerossl-bindizr` for the three exact hostnames in the
[issuer selector](manifests/bindizr-issuer.yaml). This issuer cannot generate
an account key: it needs `zerossl-cloudflare-account` from the Cloudflare issuer.

cert-manager sends updates over TCP to the [Bindizr](../bindizr/README.md)
primary at `bindizr-dns.bindizr.svc.cluster.local:53`, not the public BIND
secondaries. Zone discovery and propagation checks use public DNS. Verify
delegation and replication to the authoritative secondaries before validation.
Unlike certbot, cert-manager needs no `zone:transfer` grant.

### Authorize DNS updates

For a new hostname, update the issuer selector and the
[repository checks](../../../scripts/checks/repository.sh). Grant only its exact
TXT name before requesting a certificate. Confirm `scg.skku.ac.kr` is the
authoritative zone with no intervening delegation. Patterns are relative to
that zone, not wildcards.

For initial setup, a Bindizr administrator creates the dedicated role and key
once. Verify the cluster and check for existing names before running or retrying.
The final command reveals the secret: transfer it directly to the Vault UI,
never Git, a PR, or chat.

```bash
kubectl --context admin@scg exec -n bindizr deploy/bindizr -- \
  bindizr role create alumni-acme --description "Alumni cert-manager DNS-01"

for pattern in _acme-challenge.test.alumni _acme-challenge.admin.test.alumni _acme-challenge.api.test.alumni; do
  kubectl --context admin@scg exec -n bindizr deploy/bindizr -- \
    bindizr role grant alumni-acme --zone scg.skku.ac.kr \
    --actions record:read,record:create,record:delete --pattern "$pattern" --types TXT
done

kubectl --context admin@scg exec -n bindizr deploy/bindizr -- \
  bindizr tsig-key create alumni-acme --role alumni-acme --algorithm hmac-sha256
```

Store the generated base64 value unchanged as `TSIG_SECRET` at
`kv/platform/cert-manager/bindizr`. Do not decode or re-encode it; External
Secrets handles Kubernetes Secret encoding. The key name (`alumni-acme`) and
algorithm (HMAC-SHA256) must match the issuer. Do not grant zone transfers.

On a fresh Vault, `k initialize vault` configures the policy and role. On the
existing Vault, the initial root token has been revoked: rerunning bootstrap
cannot reconcile them. A Vault platform administrator must verify them and
apply any required changes from the repository root using the Vault CLI and OIDC:

```bash
export VAULT_ADDR=https://vault.platform.scg.sh
vault login -no-print -method=oidc role=github
vault policy write cert-manager-dns argocd/platform/vault/policies/cert-manager-dns.hcl
vault write auth/kubernetes/role/cert-manager-dns \
  bound_service_account_names=cert-manager-dns-vault-auth \
  bound_service_account_namespaces=cert-manager \
  audience=vault token_policies=cert-manager-dns \
  token_no_default_policy=true token_ttl=1h token_max_ttl=8h
```

### Secret delivery and verification

The `cert-manager-dns` SecretStore uses only ServiceAccount
`cert-manager/cert-manager-dns-vault-auth`. Its Vault policy limits KV reads
to `kv/data/platform/cert-manager/bindizr`, outside the managed application
role's access. The ExternalSecret refreshes key `tsig-secret` in
`cert-manager/bindizr-rfc2136` every minute.

Prepare the key and Vault access before merging issuer changes. Changing only
`http.certificateIssuer` preserves Certificate and TLS Secret names. Do not
delete TLS Secrets to trigger renewal. After Argo CD reconciles, check:

```bash
kubectl --context admin@scg get secretstore,externalsecret -n cert-manager
kubectl --context admin@scg get clusterissuer zerossl-bindizr
kubectl --context admin@scg get certificates,certificaterequests,orders,challenges -n alumni-production
kubectl --context admin@scg get application alumni-production -n argocd
```

Expect the ExternalSecret and certificates to become Ready, challenges to
complete, and the Application to become Healthy. If updates are refused, verify
the exact relative-name grants, algorithm, key name, and primary endpoint. If
records are presented but checks stay pending, inspect public NS delegation and
secondary replication.

## Changes and diagnosis

Keep the chart pin synchronized with `cert-manager.version` in
[`state.yaml`](../../../state.yaml) and preserve CRD installation and Gateway
API support. Treat changes to the shared issuer, ACME account, DNS provider,
or wildcard names as a platform-wide certificate migration. Never put the EAB
HMAC key or Cloudflare token in manifests or values.

For failed issuance, check the issuer first, then the Certificate,
CertificateRequest, Order, and Challenge in sequence.
