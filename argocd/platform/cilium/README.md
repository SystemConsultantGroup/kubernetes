# Cilium

Cilium provides Pod networking, kube-proxy replacement, and network policy.
[Envoy Gateway](../envoy-gateway/README.md) handles Gateway API traffic.

## Bootstrap and ownership

A functioning CNI is required before Argo CD pods can run. `k install cilium`
therefore renders and applies the pinned Gateway API and Cilium manifests during
bootstrap. Once the root Application exists, this Application reconciles the
same Cilium chart and values with pruning and self-healing.

For upgrades, change the [version pin](../../../state.yaml), [Application
revision](application.yaml), and any [values](values.yaml) together in Git.
Let Argo CD deploy the change rather than upgrading with the Cilium CLI.

## Talos settings

The [Talos patch](../../../patches/cilium.yaml) disables the built-in CNI and
kube-proxy. Keep the chart's Kubernetes IPAM, kube-proxy replacement, host
cgroups, KubePrism endpoint (`localhost:7445`), and explicit capabilities.

Cilium Envoy is disabled because Envoy Gateway owns the host-networked public
proxy. The cluster has no remaining Cilium L7 policies; do not enable both
host-networked Envoy implementations on the same listener node.
