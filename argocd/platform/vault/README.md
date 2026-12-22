# Vault

To [manage application values](#managing-application-values), sign in to
<https://vault.platform.scg.sh> with GitHub via OIDC. No change to application
metadata or Vault configuration is needed.

The official Helm chart runs a single Raft member with automatic unseal through
the Transit-compatible Cloudflare Worker at `kms.vault.platform.scg.sh`. Vault
is **not highly available**. Do not increase `server.ha.replicas` without
independent nodes and storage for a Raft quorum.

## Storage and TLS

Vault requests two retained `local-data` volumes:

- 10 GiB at `/vault/data` for integrated Raft storage;
- 10 GiB at `/vault/audit` for file audit logs.

Both volumes are node-local. Their PersistentVolumes use `Retain` and reside on
the separately declared Talos `data` user volume at `/var/mnt/data`. The
repository's `k reset` command wipes only `STATE` and `EPHEMERAL`, not this user
volume. Loss or erasure of the SCC data RAID still destroys both volumes.

cert-manager issues `vault-server-tls` for `vault.platform.scg.sh`. The public
Gateway terminates client TLS and uses `BackendTLSPolicy` to establish and
validate a second TLS connection to `vault-active:8200`. The public ZeroSSL
issuer chain is pinned in `vault-backend-ca`; update that bundle if cert-manager
changes issuer chains.

## Transit seal credentials

[`../../../secrets/vault.yaml`](../../../secrets/vault.yaml) stores encrypted
copies of:

- `VAULT_TRANSIT_SEAL_TOKEN`, shared between Vault and the Worker's
  `KMS_AUTH_TOKEN` binding;
- `VAULT_TRANSIT_SEAL_KEY_V1`, the recovery copy of the Worker's `KMS_KEY_V1`
  binding.

`k initialize vault` writes the token to `vault/vault-transit-seal`. **Never
replace `KMS_KEY_V1` after initialization.** Follow the
[Worker rotation procedure](../../../workers/kms/README.md#key-rotation) and
retain old versions.

To restore the original Worker bindings, run these commands from the repository
root. Pass recovery values only through standard input:

```bash
sops decrypt --extract '["VAULT_TRANSIT_SEAL_KEY_V1"]' secrets/vault.yaml |
  (cd workers/kms && bun run wrangler secret put KMS_KEY_V1)
sops decrypt --extract '["VAULT_TRANSIT_SEAL_TOKEN"]' secrets/vault.yaml |
  (cd workers/kms && bun run wrangler secret put KMS_AUTH_TOKEN)
```

## Initialization

This live operation can initialize a new Vault. Check the
[prerequisites](../../../scripts/k.commands/initialize/vault.md#prerequisites),
including SOPS access, a healthy Worker, and Argo CD reconciliation of Vault,
cert-manager, the Gateway, and `local-data`. Once authorized, run:

```bash
k initialize vault
```

- **Fresh data volume:** The command SOPS-encrypts the one-time initialization
  response into `secrets/vault-recovery.yaml`, then configures auditing, KV v2,
  Kubernetes roles and policies, and OIDC. Commit the new encrypted recovery
  file. If encryption fails, immediately secure the temporary plaintext file at
  the reported path. Vault cannot issue the response again.
- **Initialized Vault:** The command checks that the recovery file decrypts and
  retains it. It reconciles roles, policies, and OIDC only with a valid initial
  root token. That token has been revoked and removed on this deployment.
  A platform operator must [sign in](#operator-authentication) and apply reviewed
  policy or authentication changes as a separate planned operation.

Break-glass root token generation requires three of the five recovery shares
for the current Raft data. These shares cannot replace the Worker key or unseal
Vault if that key is lost.

## Operator authentication

Vault uses Argo CD's bundled Dex as an OIDC provider. Dex delegates to the
existing GitHub OAuth application and emits GitHub team claims. The mappings are:

- `SystemConsultantGroup:active` receives `github-active`, which manages secret
  values and versions under `kv/`;
- `SystemConsultantGroup:platform` receives `github-platform`, which administers
  Vault.

The `platform` team is nested under `active`, so platform operators receive both
policies. Vault has a distinct Dex client secret in `secrets/bootstrap.yaml`;
it does not reuse Argo CD's downstream session or client identity.

The unauthenticated Vault UI presents OIDC as its default method and keeps token
login under **Other** for break-glass access. From the CLI, use:

```bash
export VAULT_ADDR=https://vault.platform.scg.sh
vault login -no-print -method=oidc role=github
```

The CLI stores the token without displaying it. Tokens last one hour and can
be renewed up to eight hours. Use `vault token renew >/dev/null` to renew an
active session without printing the token.

Test a platform login before revoking the initial root token and removing it
from `vault-recovery.yaml`. Recovery shares remain the break-glass mechanism if
Dex or GitHub is unavailable.

## Application access

Vault bootstrapping creates one `applications` Kubernetes-auth role and policy
for all managed application SecretStores. The role accepts the `vault-auth`
ServiceAccount from any namespace and can read every three-segment path below
`kv/data/applications/`.

The [managed ApplicationSets](../../application-sets/instances.yaml) enable
[Vault integration](../../charts/application/README.md#managed-vault-environment)
for stable and preview instances. Generated paths separate applications and
environments by convention, **not by Vault authorization**. Chart and
authentication changes require platform review.

### Managing application values

Members of the GitHub `active` team can sign in to the
[Vault UI](https://vault.platform.scg.sh) via OIDC and edit these KV v2 paths:

| Instance | Path |
| --- | --- |
| Production | `kv/applications/<application>/production/<workload>` |
| Testing | `kv/applications/<application>/testing/<workload>` |
| Preview override | `kv/applications/<application>/preview/<workload>` |

Previews inherit testing values, then apply overrides shared by all pull
requests for that workload. **Keep testing credentials safe for unreviewed
preview code.** If no source path exists, the environment Secret is absent;
validate required values at startup.

[External Secrets](../external-secrets/README.md) polls every 15 seconds.
When the generated Secret changes, [Reloader](../reloader/README.md) rolls the
managed Deployment.

Use portable environment-variable keys such as `DATABASE_URL`. Enter values
through an approved secret-handling workflow; do not put plaintext values in Git,
shell history, command output, or documentation.

## MySQL backup access

The dedicated `mysql-backups` Kubernetes-auth role accepts only the
`mysql/mysql-backup-vault-auth` ServiceAccount and can read only
`kv/data/platform/mysql/s3`. Separate `ExternalSecret` resources map the central
MinIO and alumni R2 keys into `mysql/mysql-backup-s3` and `mysql/mysql-alumni-r2`,
respectively. Both use the dedicated role, not the namespace-wildcard managed
application role. See [MySQL backup setup](../mysql/README.md#alumni-cloudflare-r2)
before adding or rotating the R2 credentials.

On this deployment, [initialization](#initialization) does not update the live
role or policy. A platform operator must apply reviewed changes through OIDC.

## Certificate DNS access

The `cert-manager-dns` Kubernetes-auth role accepts only the
`cert-manager/cert-manager-dns-vault-auth` ServiceAccount. Its policy reads only
`kv/data/platform/cert-manager/bindizr`. Patch `PLATFORM_TSIG_SECRET` for the
shared DNS-01 key without replacing `TSIG_SECRET` for Alumni, or vice versa.
This role is separate from the application and Bindizr database roles.
Bootstrap configures a fresh Vault; a platform operator must apply changes to
the existing cluster. See the [cert-manager procedure](../cert-manager/README.md#dns-01-through-bindizr)
for key creation, Vault setup, and verification.

## Operations

Use the public address for operator commands:

```bash
export VAULT_ADDR=https://vault.platform.scg.sh
vault status
```

This repository restores infrastructure, not Vault data, and does not contain
Raft snapshots. The separate data user volume survives `k reset`, but erasing or
losing that volume requires new Raft data and a replacement
`vault-recovery.yaml`. Recovering existing data requires an independent encrypted
backup and a tested restore procedure.
