# manifests

Renders state-derived Kubernetes manifests without applying them.

## Output

The command renders into a temporary directory, then deletes the old
`.rendered/` tree and moves the new one into place. Do not keep local edits
there. Paths below are relative to `.rendered/`:

| Path | Contents |
| --- | --- |
| `bootstrap/gateway-api.yaml` | Pinned Gateway API standard CRDs |
| `bootstrap/cilium.yaml` | Pinned Cilium chart and shared Talos-compatible values |
| `bootstrap/argocd.yaml` | Pinned Argo CD chart and repository values |
| `gitops/root.yaml` | Root Argo CD Kustomization |
| `gitops/platform/` | Repository-local platform Kustomizations |
| `applications/` | Every custom and managed application instance |

Bootstrap rendering uses component versions from `state.yaml`. GitOps
Applications repeat remote revisions because Argo CD reads the repository
without the operator command; repository checks require those revisions to
match `state.yaml`.

Managed instances render with their destination namespace, matching Argo CD's
resolution of explicit local Service references. Production output includes
rule-level CIDR policies when a workload declares `http.allowCIDRs`; testing and
preview never receive these policies. Inspect them alongside the routes before
requesting an operational change.

## Usage

```bash
k render manifests
```

## Prerequisites

- Run inside `nix develop`.
- Network access to GitHub and the Cilium and Argo CD Helm repositories is
  available.
- Application and platform source files are locally renderable.

The command accepts no arguments and does not need cluster credentials or
change the cluster. Git ignores `.rendered/`.
