# talos

Checks direct Talos API access on every node, then cluster health.

## Behavior

1. The command contacts each node in `state.yaml` directly. All nodes share
   one 10-minute deadline for API retries, not 10 minutes per node.
1. It then runs a separate `talosctl health` check through the main node,
   passing all declared control-plane addresses so discovery cannot omit a
   joining node.

Health errors can be transient while services start. Check the final exit
status before treating the cluster as ready.

## Usage

```bash
k wait talos
```

## Prerequisites

- `talosconfig` exists at the repository root; ensure it with
  `k ensure talosconfig`.
- Every node in `state.yaml` is reachable.

The command accepts no arguments and returns a non-zero status when a health
check fails.
