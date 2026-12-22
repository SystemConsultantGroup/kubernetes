# cilium

Bootstraps the pinned Gateway API definitions and Cilium before Argo CD can run.

## Behavior

The standalone command runs `k render manifests`; a full `k install` reuses
its earlier render. Both apply the Gateway API and Cilium manifests with
server-side apply and the `argocd-controller` field manager so Argo CD can
take over without a competing field manager.

`k wait kubernetes Cilium` checks **all namespaces**, not just Cilium. An
unrelated failed pod stops the wait, and active pods have 10 minutes to
become Ready. Check the reported pods before retrying.

The shared values enable Kubernetes IPAM, kube-proxy replacement, and the
required Talos security and cgroup settings. Installing the Gateway API CRDs
does not enable Cilium's Gateway controller or Envoy. Both stay disabled;
Argo CD deploys Envoy Gateway separately for public traffic.

## Usage

```bash
k install cilium
```

## Prerequisites

- Kubernetes is installed and reachable through the repository kubeconfig.
- `state.yaml` contains the Gateway API and Cilium versions.
- `k render manifests` can download the pinned artifacts and render the
  repository locally.

The command accepts no arguments and changes cluster-scoped resources without
prompting. After Argo CD bootstrap, upgrade Cilium and Gateway API through Git
instead of rerunning this command.
