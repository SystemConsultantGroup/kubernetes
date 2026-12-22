# kubernetes

Upgrades the Kubernetes control plane to `kubernetes.version` in `state.yaml`.

## Behavior

If the Kubernetes server already runs the pinned version, the command exits
without changes. Otherwise it:

1. runs `talosctl upgrade-k8s --dry-run` against the main node;
1. asks for confirmation after a successful dry run, unless `--yes` is set;
1. applies the upgrade through the main node; and
1. runs `k wait talos` to check all declared control-plane nodes.

`--yes` skips only the prompt, not the dry run. If the final health check
fails, investigate and rerun `k wait talos` after recovery. Rerunning the
upgrade skips that check when the versions already match.

## Usage

```bash
k upgrade kubernetes [--yes]
```

## Prerequisites

- The cluster is reachable through the repository kubeconfig.
- `talosconfig` can reach every node in `state.yaml` for the health check.
- `state.yaml` contains `kubernetes.version`.
- Talos supports the target Kubernetes version.

The command does not change `state.yaml`; update and review the pinned version
before running it.
