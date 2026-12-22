# apply

Applies Talos machine configurations to every node in `state.yaml`.

> [!CAUTION]
> There is no confirmation prompt, dry run, or single-node option. Review node
> addresses, disk selectors, patches, and versions before running.

## Usage

```bash
k apply
```

## Behavior

The command first decrypts `secrets/talos.yaml`, generates every declared
node's control-plane configuration, applies the node and shared patches, and
validates every result in strict metal mode. It does not modify a node unless
all configurations pass local validation.

For each node, the command tries authenticated Talos access first. If that
fails, it uses `--insecure` only if the unauthenticated `machinestatus` query
succeeds. This fallback is for nodes in maintenance mode.

A failed connection or apply stops the run without rolling back earlier nodes.
Check which nodes changed before retrying. Temporary decrypted and generated
files are removed on exit.

## Prerequisites

- Run inside `nix develop`.
- `state.yaml` defines the cluster, versions, endpoint, and nodes.
- `secrets/talos.yaml` is decryptable with the local age key.
- `patches/<node>.yaml`, `patches/worker.yaml`, and `patches/cilium.yaml` exist.
- All nodes are reachable. For configured nodes, prepare the repository
  `talosconfig` with `k ensure talosconfig` first.
