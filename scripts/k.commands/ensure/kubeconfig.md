# kubeconfig

Ensures usable local Kubernetes credentials.

## Behavior

The command keeps the repository-root `kubeconfig` if
`kubectl auth can-i get namespaces` succeeds with a five-second request
timeout. This tests permission, not whether the file targets the cluster in
`state.yaml`.

Otherwise it asks the main Talos node for a replacement and repeats the check
with a ten-second request timeout. It replaces the file only if the check
passes, without merging contexts. The resulting file has mode `600`.

## Usage

```bash
k ensure kubeconfig
```

## Prerequisites

- The Kubernetes API is reachable.
- For replacement, the main Talos node is reachable and `talosconfig` is
  valid. Use `k ensure talosconfig` to prepare it.

The command accepts no arguments and does not change cluster resources.
