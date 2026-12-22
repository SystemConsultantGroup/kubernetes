# Operator commands

[`k`](k) is for platform engineers. Application developers use the
[application guide](../applications/README.md) and pull requests instead.
Start at the repository root:

```bash
nix develop
k --help
```

The shell adds `scripts/` to `PATH`, provides the repository's main tooling,
and points `TALOSCONFIG` and `KUBECONFIG` at ignored files in the repository
root. Help and encrypted-secret management do not load cluster state, so they
remain available while repairing `state.yaml`.

Use `--help` to inspect a command **without running it**, for example
`k install --help` or `k install kubernetes --help`. Without a subcommand,
`k install` runs the full live bootstrap without prompting, `k ensure` checks
both credentials, and `k render` writes both the schema and manifests.

## Commands

| Command | Purpose |
| --- | --- |
| `k secrets` | Validate and edit encrypted values and manage age recipients |
| `k ensure` | Validate and repair local Talos and Kubernetes credentials |
| `k render` | Render state-derived schemas and Kubernetes manifests |
| `k install` | Bootstrap Kubernetes, Cilium, and the Argo CD GitOps root |
| `k initialize` | Set up Grafana Secrets or initialize Vault |
| `k apply` | Apply Talos machine configurations to every declared node |
| `k upgrade` | Upgrade Talos or Kubernetes to the version in `state.yaml` |
| `k reset` | Wipe and reboot a Talos node |
| `k wait` | Wait for Talos or Kubernetes health |
| `k forward` | Forward Argo CD to localhost |

## Local checks

These commands do not contact the cluster. `k secrets check` requires a
configured age key. Both render commands download pinned artifacts.

```bash
k secrets check
k render application-schemas --check
k render manifests
nix flake check
```

See [repository checks](checks/README.md) for what `nix flake check` covers.

## Local artifacts

`k ensure talosconfig` and `k ensure kubeconfig` write local credentials at the
repository root. Never share or commit these files. `k render manifests`
replaces `.rendered/` with local output. Review it for environment details
before sharing. Git ignores all three paths.

## Safety

Review [`state.yaml`](../state.yaml), node patches, and `k <command> --help`
before changing the cluster. The help pages live in [`k.commands/`](k.commands/).

- `k install`, `k initialize <command>`, and `k apply` make live changes
  without confirmation. `k apply` targets **every declared node**.
- `k upgrade <command>` and `k reset` prompt unless given `--yes`. `k reset`
  wipes `STATE` and `EPHEMERAL` on the selected node (the main node by default).
