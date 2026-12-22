# Vault KMS Worker

[Vault](../../argocd/platform/vault/README.md) depends on this Cloudflare Worker
at `kms.vault.platform.scg.sh` for Transit auto-unseal. Argo CD does not deploy
it. **Losing a key version can make Vault data unrecoverable.** Recovery shares
don't replace the Worker or its keys.

## Check availability

`GET /healthz` returns `200` when the current key can load and the token is
configured, or `503` if the check fails. It doesn't verify Vault's token, older
keys, or a real unseal. For a recovery, check the [original binding backups](../../argocd/platform/vault/README.md#transit-seal-credentials)
before changing anything. Never generate a replacement for a missing key version.

## Security model

Anyone who can deploy Worker code can read its secret bindings. Protect deployment
access separately from Kubernetes and Vault credentials. Keep every key version
in an offline, access-controlled backup. Never log request bodies or put secrets
on a command line. This service doesn't provide HSM-style non-exportable keys.

The Worker supports only `GET /healthz` and `PUT` or `POST` to
`/v1/transit/encrypt/vault-root` and `/v1/transit/decrypt/vault-root`. Both
Transit endpoints require `X-Vault-Token`. Encryption uses AES-256-GCM with a
fresh 96-bit nonce and authenticates the key version. Ciphertexts use
`vault:vN:<base64url>`. The Worker retains no request state.

## Local development

From the repository root:

```bash
nix develop
cd workers/kms
bun install --frozen-lockfile
bun run check
bun run wrangler deploy --dry-run
```

`bun run check` runs type checking and unit tests. To run `bun run dev`, copy
`.dev.vars.example` to the ignored `.dev.vars` and supply **local-only** test
values for both bindings. Use the key format below.

## Cloudflare configuration

For a **new** deployment, authenticate Wrangler to the Cloudflare account that
owns `platform.scg.sh`. Prepare and securely back up both bindings first:

| Binding | Value |
| --- | --- |
| `KMS_AUTH_TOKEN` | Long random token matching Vault's `VAULT_TRANSIT_SEAL_TOKEN` |
| `KMS_KEY_V1` | Exactly 32 cryptographically random bytes, encoded with standard base64; preserve the original as `VAULT_TRANSIT_SEAL_KEY_V1` |

From `workers/kms`, enter each secret at the prompt. These commands affect the
live Worker. Deploy only after both secrets exist.

```bash
bun run wrangler secret put KMS_AUTH_TOKEN
bun run wrangler secret put KMS_KEY_V1
bun run deploy
```

[Wrangler configuration](wrangler.jsonc) creates the custom domain and disables
`workers.dev` and preview URLs. Check `/healthz` before initializing Vault.

## Vault configuration

The [Vault seal settings](../../argocd/platform/vault/values.yaml) use the
Worker's HTTPS address, `transit` mount, `vault-root` key, and token from the
`vault-transit-seal` Kubernetes Secret. Keep `disable_renewal` enabled: the
Worker does not implement token renewal.

Change the Worker domain and Vault address together. Adding a seal to an
initialized Vault or changing its mount or key name requires a planned seal
migration, not an ordinary key rotation.

### Optional mutual TLS

mTLS is off. Before enabling it, configure Cloudflare client-certificate
validation for the custom domain and configure Vault to present its certificate.
Then set `REQUIRE_MTLS` to `true` in `wrangler.jsonc` and redeploy. Only `true`
and `false` are valid. The Worker requires `certVerified: SUCCESS` and rejects
revoked certificates. Keep token authentication enabled.

## Key rotation

**Never overwrite a key version.** Rotation is a deployment change, not an HTTP
operation. To move from `v1` to `v2`:

1. Generate and securely back up a fresh 32-byte key in the same format.
1. Add `KMS_KEY_V2` with `bun run wrangler secret put KMS_KEY_V2`. Keep `KMS_KEY_V1`.
1. Set `CURRENT_KEY_VERSION` to `v2` in `wrangler.jsonc`. Run the local checks,
   deploy the reviewed change, and verify `/healthz`.
1. Verify that old ciphertext remains readable and new ciphertext uses the new
   version before relying on it. Retain every key that may protect stored data
   or backups. Use increasing version numbers for future rotations.

Vault has **one Raft member**. A restart interrupts service. Plan any live
unseal verification separately with approval, a maintenance window, and a
recovery plan; there is no standby to test first.
