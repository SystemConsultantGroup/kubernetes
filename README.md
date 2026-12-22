# SCG Kubernetes

This repository defines the `scg` cluster. Argo CD follows `main` with pruning
and self-healing enabled. **Merging a change under `applications/` or `argocd/`
can deploy or delete live resources.** Change managed resources in Git, not
directly in the cluster.

## Application owners

Start with the [application guide](applications/README.md). Choose one layout
per application and submit a pull request. You don't need cluster credentials
or the platform-only `k` command.

- **Managed:** put runtime settings in `meta.yaml` and pin source commits and
  image digests under `instances/`. See the [example](applications/example/README.md)
  and [delivery workflows](.github/workflows/README.md).
- **Custom:** use `kustomization.yaml` instead. Target only your application's
  namespace.

Never commit plaintext credentials.

## Platform operators

Use Nix with flakes enabled. From the repository root, enter the development
shell and run the local checks before opening a pull request:

```bash
nix develop
nix fmt -- --ci .
nix flake check
```

| Task | Start here |
| --- | --- |
| Get operator access | [Encrypted secrets and age recipients](secrets/README.md) |
| Bootstrap, upgrade, or recover the cluster | [Operator commands](scripts/README.md) and `k --help` |
| Review nodes, disks, and version pins | [Cluster state](state.yaml) and [Talos patches](patches/README.md) |
| Change GitOps or troubleshoot a service | [Argo CD](argocd/README.md) and [platform components](argocd/platform/README.md) |
| Maintain Vault auto-unseal | [Cloudflare Workers](workers/README.md), deployed separately from Argo CD |

> [!CAUTION]
> Don't use live operations to validate a change. `k apply` reconfigures every
> declared node. `k reset` wipes the selected node's Talos `STATE` and `EPHEMERAL`
> partitions. Review the target, disk selectors, and command help first.

[Working notes](working/) record past investigations, not current procedures.
