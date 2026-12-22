# ensure

Checks and refreshes local Talos and Kubernetes credentials.

## Usage

```text
k ensure [command]
```

With no subcommand, `k ensure` runs both steps in order. During bootstrap,
run `k ensure talosconfig` first and wait for the Kubernetes API before
running `k ensure kubeconfig`.

## Subcommands

- `talosconfig` generates credentials locally from `state.yaml` and
  `secrets/talos.yaml`. The local age key must decrypt that file.
- `kubeconfig` keeps credentials that can `get namespaces` through the
  Kubernetes API. Otherwise it requests a replacement from the main Talos node.

Both files are written at the repository root with mode `600` and ignored by
Git. These commands do not change cluster resources.
