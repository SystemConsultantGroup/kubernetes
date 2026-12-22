# remove

Removes a named age recipient and rekeys every encrypted repository secret.

> [!CAUTION]
> This changes the recipient list without confirmation. `sops updatekeys`
> does not rotate data keys or credentials. The recipient can still decrypt
> revisions they had access to in Git. Plan any required rotation separately.

## Behavior

Use `k secrets recipients list` to verify the alias. The command rejects
unknown aliases and removal of the last recipient, but it can remove your own
recipient. Confirm another operator has working access first.

For a valid alias, it updates `secrets/state.yaml`, regenerates `.sops.yaml`,
and runs `sops updatekeys --yes` for every encrypted top-level YAML file.

If rekeying fails, the recipient map, `.sops.yaml`, and secret files are
restored from backups.

## Usage

```bash
k secrets recipients remove <name>
```

The command accepts exactly one alias and no flags.

## Prerequisites

- Run inside `nix develop`.
- `secrets/state.yaml` and `.sops.yaml` exist.
- SOPS can decrypt and rekey the existing encrypted secrets with the local age
  key.
