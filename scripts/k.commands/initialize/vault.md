# vault

Initializes or configures the Vault deployment managed by Argo CD.

> [!CAUTION]
> This changes live resources without prompting. If you expect existing data,
> verify the Raft volume **before running**. The command initializes empty
> storage automatically and replaces `secrets/vault-recovery.yaml`.

## Usage

```bash
k initialize vault
```

## Prerequisites

- The repository kubeconfig reaches the cluster. Argo CD tracks `main` and
  has deployed Vault, cert-manager, the Gateway, and `local-data`.
- The KMS Worker is healthy at `https://kms.vault.platform.scg.sh`.
- The local age key decrypts `secrets/vault.yaml` (Worker key backup and
  Transit token) and `secrets/bootstrap.yaml`. The command checks **all**
  bootstrap values, not just the Vault Dex client secret.
- For fresh storage, SOPS can encrypt and decrypt the new recovery file. For
  initialized storage, the existing recovery file is present and decryptable.

## Behavior

Every run checks the Worker, applies `vault/vault-transit-seal` from the
Transit token, and waits for `vault-0` and its API.

**Fresh storage:** The command initializes Vault with five recovery shares
(threshold three), then encrypts and verifies the one-time response with SOPS.
It enables file auditing, KV v2 at `kv`, and Kubernetes authentication. After
configuring policies and roles, it waits for
`https://vault.platform.scg.sh/v1/sys/health`.

**Initialized storage:** The command checks that the recovery file decrypts
and retains it. It skips privileged configuration if the initial root token is
missing or fails validation. It does not repeat audit, KV, or Kubernetes auth
setup or check public health. A successful rerun does not verify those steps.

With a valid initial root token, both paths configure:

- GitHub login through Argo CD Dex and policies for `active` and `platform`;
- the shared managed-application policy and Kubernetes auth role; and
- namespace-scoped roles and policies for MySQL backups, Bindizr database
  access, and cert-manager DNS.

## Recovery

Vault cannot return the initial root token or shares again. If encryption or
verification fails after initialization, secure the mode-`0600` plaintext
file at the reported path immediately. Preserve and verify an encrypted copy
before removing the temporary directory. Never commit plaintext.

Commit the encrypted recovery file after fresh initialization, even if a
later step fails. It belongs to that Raft data, not a replacement volume, and
cannot replace the Worker key. See the
[Vault guide](../../../argocd/platform/vault/README.md) for login verification,
root token retirement, and recovery limits.
