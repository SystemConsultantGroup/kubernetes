# Encrypted cluster secrets

Platform operators use `k secrets` inside `nix develop`. For application
runtime values, use [Vault](../argocd/platform/vault/README.md#managing-application-values)
instead. Never print decrypted values, commit plaintext, or put credentials in
application metadata, platform values, patches, or documentation.

## Grant access

1. Run `k secrets recipients me` to create or find your local age key. Send
   **only the public recipient** (`age1…`) to an existing operator.
1. After approval, the operator runs `k secrets recipients add <name> <recipient>`
   and commits the recipient map, generated SOPS configuration, and rekeyed files
   together.
1. Pull the change and run `k secrets check` to verify local access and encryption.

The default key path is `${XDG_CONFIG_HOME:-$HOME/.config}/sops/age/keys.txt`.
Use `SOPS_AGE_KEY_FILE` to override it. Keep the private key out of Git.

## Change access

List aliases with `k secrets recipients list`. After approval, remove an alias
with `k secrets recipients remove <name>`. Adding or removing a recipient
updates access to **every encrypted file**. Never hand-edit the generated
[`.sops.yaml`](../.sops.yaml).

Removing a recipient doesn't erase Git history or rotate underlying credentials.
If access must end, plan credential rotation separately with the service owners.

## Edit values

Use `k secrets edit <name>` without the `.yaml` suffix. For example,
`k secrets edit bootstrap` opens the bootstrap values through SOPS. Keep all
secret YAML encrypted in Git; [`state.yaml`](state.yaml) contains only public
recipient aliases and keys.

| File | Purpose and prerequisites |
| --- | --- |
| `talos.yaml` | Cluster secrets for Talos machine configuration |
| `bootstrap.yaml` | [Required Argo CD, Dex, Grafana, Cloudflare, and ZeroSSL values](../scripts/k.commands/install/argocd.md#prerequisites) for `k install` |
| `vault.yaml` | Transit token and Worker key recovery copy for [Vault initialization](../argocd/platform/vault/README.md#transit-seal-credentials) |
| `vault-recovery.yaml` | Generated recovery shares tied to the current Raft data. Retire the initial root token only after [verifying operator access](../argocd/platform/vault/README.md#operator-authentication). |

The bootstrap Cloudflare token needs zone read, DNS edit, and access to read
the configured tunnel token. Editing an encrypted file alone does not update
live credentials. For existing Grafana credentials, follow the [monitoring
procedure](../scripts/k.commands/initialize/monitoring.md) rather than rerunning
cluster bootstrap.
