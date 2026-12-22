# kubernetes

Installs Kubernetes on Talos and ensures local credentials.

This runs `k apply` on **every declared node** without prompting, even if
etcd is already running. Review addresses, disk selectors, and patches first.

## Behavior

The command runs these steps in order:

1. ensures `talosconfig` matches `state.yaml` and encrypted Talos secrets;
1. runs `k apply` for every declared node;
1. attempts etcd bootstrap if `talosctl etcd members` fails on the main node;
1. runs `k wait talos` to check all declared control-plane nodes; and
1. runs `k ensure kubeconfig` to check or retrieve Kubernetes credentials.

A failed member query can mean a connection problem, not just an empty
cluster. Bootstrap retries every 10 seconds for up to 10 minutes while Talos
starts. Check connectivity and etcd state before retrying a failed install.

## Usage

```bash
k install kubernetes
```

## Prerequisites

- `secrets/talos.yaml` is decryptable with the local age key.
- Every declared node has `patches/<node>.yaml`, plus the shared worker and
  Cilium patches.
- `state.yaml` pins the Talos schematic, Talos version, and Kubernetes version.
- All nodes are reachable. For first boot in maintenance mode, `k apply`
  uses `--insecure` only if the unauthenticated `machinestatus` query succeeds.

The command accepts no arguments. Both credential files use mode `600`.
