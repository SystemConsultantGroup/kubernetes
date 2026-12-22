# edit

Opens a named encrypted secret with SOPS.

## Behavior

Pass the name only, without `secrets/` or `.yaml`. Use a lowercase letter or
digit first, then lowercase letters, digits, `.`, `_`, or `-`. The public
recipient map `state` is not editable here.

Before opening `secrets/<secret>.yaml` in SOPS, the command regenerates
`.sops.yaml` from `secrets/state.yaml` and the top-level secret filenames.

Omit the name to list available secrets. Any argument count other than one
prints that list and exits with a usage error.

## Usage

```bash
k secrets edit <secret>
```

## Prerequisites

- Run inside `nix develop`.
- The selected secret and `secrets/state.yaml` exist.
- The local age key can decrypt the selected file.

SOPS controls the editor and writes the file back encrypted.
Never copy plaintext out of the editor or commit a decrypted file.
