# talosconfig

Ensures local Talos credentials match declared cluster state.

## Behavior

The command renders an expected configuration from the cluster name, endpoint,
install image, and versions in `state.yaml`, plus encrypted
`secrets/talos.yaml`. It configures the main node as the endpoint and compares
the result with `talosconfig`.

The command keeps an identical file and replaces a missing or different one.
It sets mode `600` and removes the temporary decrypted input on exit.

## Usage

```bash
k ensure talosconfig
```

## Prerequisites

- `state.yaml` defines the cluster name, endpoint, and versions.
- `secrets/talos.yaml` is decryptable with the local age key.

The command accepts no arguments and does not contact or change the cluster.
Use `k wait talos` to check live connectivity and cluster health.
