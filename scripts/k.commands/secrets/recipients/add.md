# add

Adds a named age recipient and rekeys every encrypted repository secret.

> [!CAUTION]
> This grants access to all repository secrets without confirmation. Verify
> the alias and public recipient with the intended operator before running.

## Behavior

The command validates the alias and `age1...` recipient, rejects duplicate
aliases or recipients, updates `secrets/state.yaml`, regenerates `.sops.yaml`,
and runs `sops updatekeys --yes` for every encrypted top-level YAML file.
An existing alias with the same recipient is reported as already configured.

If any rekey step fails, the recipient map, `.sops.yaml`, and secret files are
restored from backups.

## Usage

```bash
k secrets recipients add <name> <recipient>
```

`<name>` starts with a lowercase letter or digit and may contain lowercase
letters, digits, `.`, `_`, and `-`.
`<recipient>` is the public `age1...` value from `k secrets recipients me`,
never a private key.

## Prerequisites

- Run inside `nix develop`.
- `secrets/state.yaml` and `.sops.yaml` exist.
- At least one encrypted secret exists, and the local age key lets SOPS
  decrypt and rekey every encrypted secret.
