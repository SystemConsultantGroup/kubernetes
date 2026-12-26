# cert-manager

For a new managed production hostname, set `http.domain` in application
metadata. The [application chart](../../charts/application/README.md#production-domains)
selects the issuer per hostname and requests a certificate unless
`external: true`. cert-manager handles issuance and renewal.

| Hostname | Default issuer | Platform action before merge |
| --- | --- | --- |
| `scg.skku.ac.kr`, `icc.skku.ac.kr`, or a subdomain of either | `zerossl-bindizr` | [Authorize the exact challenge name](#authorize-a-hostname) in its zone |
| `cssys.cs.skku.ac.kr`, `eeegrd.skku.edu` (exact names) | `zerossl-bindizr` | Verify the public challenge CNAME and authorize its exact target |
| Other names | `zerossl-cloudflare` | Confirm the configured Cloudflare account can validate the zone |

DNS-01 works before traffic moves. It does not change address records.
[ExternalDNS](../external-dns-scg.sh/README.md) manages only `scg.sh`.

## DNS-01 through Bindizr

The [Bindizr issuer](manifests/bindizr-issuer.yaml) uses the shared
`platform-acme` key for the two direct zones and the exact delegated CSE and
Exhibition hostnames. Only the delegated-hostname solver follows a challenge
CNAME. The three exact Alumni
matches still take priority over zone matches and use `alumni-acme`. A solver
selector chooses a key; only the key's Bindizr grants authorize updates.

### Authorize a hostname

Before merging the application, confirm that public authoritative DNS for
its challenge follows the expected path and serves changes made in Bindizr.
For a direct hostname, confirm there is no intervening delegation. For
`cssys.cs.skku.ac.kr`, confirm the public CNAME from
`_acme-challenge.cssys.cs.skku.ac.kr` to
`_acme-challenge.cssys.cs.scg.skku.ac.kr`. Grant only the target in
`scg.skku.ac.kr`, not the original name or the whole CSE zone.
For `eeegrd.skku.edu`, check the public CNAME for
`_acme-challenge.eeegrd.skku.edu`, confirm its target is in a managed Bindizr
zone, and authorize only that exact target. Do not assume the target name.

A Bindizr administrator checks `bindizr role grants platform-acme` and grants
only the approved challenge TXT name. Record every approved grant in
[`platform-acme-grants.yaml`](platform-acme-grants.yaml); repository checks
reject any managed `zerossl-bindizr` hostname (outside Alumni's dedicated
solver) missing from that file. Compare Git against the live role with:

```bash
diff -u \
  <(yq -r 'to_entries | .[] | "\(.value.zone) \(.value.pattern)"' argocd/platform/cert-manager/platform-acme-grants.yaml | sort) \
  <(kubectl --context admin@scg exec -n bindizr deploy/bindizr -- bindizr role grants platform-acme | awk 'NR>1 {print $3, $5}' | sort)
```

No new key, Vault entry, or issuer edit
is needed for a hostname already covered by the shared solver.

| Hostname | Grant zone | Exact TXT pattern |
| --- | --- | --- |
| `profsystem.icc.skku.ac.kr` | `icc.skku.ac.kr` | `_acme-challenge.profsystem` |
| `cssys.cs.skku.ac.kr` | `scg.skku.ac.kr` | `_acme-challenge.cssys.cs` |

For `seminar.scg.skku.ac.kr`:

```bash
kubectl --context admin@scg exec -n bindizr deploy/bindizr -- \
  bindizr role grant platform-acme --zone scg.skku.ac.kr \
  --actions record:read,record:create,record:delete \
  --pattern _acme-challenge.seminar --types TXT
```

Keep all labels relative to the zone: `api.reservation.scg.skku.ac.kr` needs
`_acme-challenge.api.reservation`. The apex uses `_acme-challenge` alone.
Review ownership carefully: a challenge name can also validate a wildcard
certificate for children of that hostname. Never grant `*` for TXT records,
which would include mail and other verification records. Bindizr supports
subtree patterns, not `_acme-challenge.*`. No zone transfer is required.

### One-time key setup

Prepare the platform key and Vault access **before merging the zone solver**.
Do not recreate the Alumni key on an existing installation. For recovery,
restore the original key and grants where possible.

| Bindizr role and key | Vault property | Secret in `cert-manager` |
| --- | --- | --- |
| `platform-acme` | `PLATFORM_TSIG_SECRET` | `platform-rfc2136` |
| `alumni-acme` | `TSIG_SECRET` | `bindizr-rfc2136` |

Check existing names before running or retrying. Create a role and matching
key once per row, not once per application. The last command reveals the key;
transfer it privately to Vault, never to Git, a PR, or chat.

```bash
role=platform-acme
kubectl --context admin@scg exec -n bindizr deploy/bindizr -- \
  bindizr role create "$role" --description "$role cert-manager DNS-01"
kubectl --context admin@scg exec -n bindizr deploy/bindizr -- \
  bindizr tsig-key create "$role" --role "$role" --algorithm hmac-sha256
```

Patch only the matching property at `kv/platform/cert-manager/bindizr`.
Preserve the other key. Store the generated base64 value unchanged; External
Secrets handles Kubernetes Secret encoding. Grant the approved challenge
names separately. To reconstruct Alumni, use `alumni-acme` for the role and
key and grant only the three names in its exact selector:

```bash
for pattern in _acme-challenge.test.alumni _acme-challenge.admin.test.alumni _acme-challenge.api.test.alumni; do
  kubectl --context admin@scg exec -n bindizr deploy/bindizr -- \
    bindizr role grant alumni-acme --zone scg.skku.ac.kr \
    --actions record:read,record:create,record:delete --pattern "$pattern" --types TXT
done
```

### Vault access

The `cert-manager-dns` SecretStore uses only ServiceAccount
`cert-manager/cert-manager-dns-vault-auth`. Its Vault policy limits KV reads
to `kv/data/platform/cert-manager/bindizr`, outside the managed application
role's access. Each ExternalSecret refreshes `tsig-secret` in its own
Kubernetes Secret every minute.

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

## Issuance and verification

`k install argocd` creates `cert-manager/cloudflare-api-token` and
`cert-manager/zerossl-eab` before reconciliation. `zerossl-cloudflare` uses
these for DNS-01 and ZeroSSL account registration. `zerossl-bindizr` cannot
generate an account key; it reuses `zerossl-cloudflare-account`. The public
Gateway uses two wildcard TLS Secrets in `gateway-system`:

| Secret | Names covered |
| --- | --- |
| `platform-wildcard-tls` | `*.platform.scg.sh` |
| `application-wildcards-tls` | `*.testing.scg.sh`, `*.preview.scg.sh` |

After Argo CD reconciles, substitute the target Application name below:

```bash
application=alumni-production
kubectl --context admin@scg get secretstore,externalsecret -n cert-manager
kubectl --context admin@scg get clusterissuer zerossl-bindizr
kubectl --context admin@scg get certificates,certificaterequests,orders,challenges -n "$application"
kubectl --context admin@scg get application "$application" -n argocd
```

Expect the ExternalSecrets and certificates to become Ready, challenges to
complete, and the Application to become Healthy. For failed issuance, check
the issuer, Certificate, CertificateRequest, Order, and Challenge in sequence.
Changing only `http.certificateIssuer` preserves Certificate and TLS Secret
names. Do not delete TLS Secrets to trigger renewal.

cert-manager sends updates over TCP to the [Bindizr](../bindizr/README.md)
primary at `bindizr-dns.bindizr.svc.cluster.local:53`, not the public BIND
secondaries. For refused updates check the selected role, exact relative-name
grant, key name, and algorithm. If presentation succeeds but validation stays
pending, check public delegation and replication to authoritative secondaries.

Keep the chart pin synchronized with `cert-manager.version` in
[`state.yaml`](../../../state.yaml) and preserve CRD installation and Gateway
API support. Treat changes to the shared issuer, ACME account, DNS provider,
or wildcard names as a platform-wide certificate migration. Never put the EAB
HMAC key or Cloudflare token in manifests or values.
