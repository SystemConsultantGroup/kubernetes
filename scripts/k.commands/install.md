# install

Bootstraps Kubernetes, Cilium, and the Argo CD GitOps root.

> [!CAUTION]
> `k install` runs the full bootstrap without confirmation, including
> `k apply` on every declared node. Use `k install --help` to inspect it.

## Usage

```text
k install [command]
```

## Subcommands

Before changing the cluster, the full command checks bootstrap values, node
entries, and required files, then runs `k render manifests`. It runs these
subcommands in order, reusing the rendered manifests:

1. `kubernetes` applies Talos configurations, bootstraps etcd if needed, and
   obtains local Kubernetes credentials.
1. `cilium` applies Gateway API and Cilium, then waits for pods across all
   namespaces.
1. `argocd` installs Argo CD, bootstrap credentials, and the root Application.

Argo CD then reconciles platform components and workloads from `main`.
Initialize fresh Vault storage separately with `k initialize vault` after
Argo CD deploys Vault.

## Prerequisites

- Review node addresses, disk selectors, and versions. All declared nodes
  must be reachable and have `patches/<node>.yaml`. The shared
  `patches/worker.yaml` and `patches/cilium.yaml` must also exist.
- The local age key decrypts `secrets/talos.yaml` and `secrets/bootstrap.yaml`.
  See `k install argocd --help` for required values and Cloudflare access.
- `k render manifests` can download the pinned artifacts and render the
  repository locally.

## If a step fails

The command stops without rolling back earlier changes. Check what succeeded,
fix the cause, and resume with the affected subcommand. Rerunning `k install`
or `k install kubernetes` reapplies all node configurations.
