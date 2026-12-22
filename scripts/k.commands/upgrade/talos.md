# talos

Upgrades Talos on every declared node to `talos.version` in `state.yaml`.

## Behavior

The command checks all node versions first. If every node is current, it
exits without changes. Otherwise it asks once for confirmation unless `--yes`
is set. It upgrades only mismatched nodes, one at a time in `state.yaml`
order, using the pinned installer image and `--wait`. It then runs
`k wait talos`.

## Usage

```bash
k upgrade talos [--yes]
```

## Prerequisites

- Every node in `state.yaml` is reachable through the repository talosconfig.
- `state.yaml` contains the target Talos version and schematic.
- The target installer image is available.

Keep `talos.version` free of a `v` prefix. The command adds it to the image
tag: `factory.talos.dev/installer/<schematic>:v<version>`.

Nodes may reboot. Do not interrupt the sequence. If it fails, check node
health and versions before retrying. If all versions already match, use
`k wait talos` to repeat just the health check.
