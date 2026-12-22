# Platform components

Use the table below to trace a problem from the affected service to its
dependencies. For an application deployment, first check the generated
Application in [Argo CD](../README.md) and its [project permissions](../projects/README.md).

## Components

| Task or symptom | Where to look, in order |
| --- | --- |
| Changes aren't appearing | [Argo CD](argocd/README.md), [ApplicationSet discovery](../application-sets/README.md), root sync order below |
| Pod or Service connectivity | [Cilium networking and policy](cilium/README.md) |
| Public route fails | [Gateway and route conditions](gateway/README.md), [Envoy Gateway controller](envoy-gateway/README.md), [Gateway API definitions](gateway-api/README.md) |
| DNS or TLS fails | [cert-manager issuers and challenges](cert-manager/README.md), [ExternalDNS for `scg.sh`](external-dns-scg.sh/README.md), [Bindizr and BIND](bindizr/README.md) |
| Private tunnel fails | [Cloudflare Tunnel](cloudflared/README.md) |
| Missing or stale environment values | [Vault paths and roles](vault/README.md), [External Secrets synchronization](external-secrets/README.md), [Reloader rollouts](reloader/README.md) |
| Volume pending or out of space | [Local path provisioner](local-path-provisioner/README.md), [Talos data volume](../../patches/README.md#disk-selectors) |
| Database or backup fails | [MySQL clusters and recovery](mysql/README.md), [Percona operator](percona-operator/README.md) |
| Metrics or logs missing | [Grafana and Prometheus](monitoring/README.md), [Loki storage](loki/README.md), [Alloy collection](alloy/README.md) |

## Sync order

The [root Kustomization](../kustomization.yaml) includes each active component's
Application in the `platform` project. Argo CD starts reconciliation in waves;
a later wave does **not** guarantee that earlier services are ready.

| Wave | Components |
| --- | --- |
| 1 | Gateway API, Cilium, Envoy Gateway, External Secrets, local path provisioner |
| 2 | Gateway, cert-manager, Percona PXC Operator, Reloader |
| 3 | Argo CD, Cloudflare Tunnel, ExternalDNS, monitoring, Loki, Alloy, MySQL, Vault, Bindizr |

When adding a component, include its Application in the root Kustomization.
Check dependencies, namespace, permissions, and cluster-scoped resources before
merging. Automated sync, pruning, and self-healing apply. Use [encrypted
bootstrap values](../../secrets/README.md) or Vault, never plaintext tokens in
component values.

## Public routing

Only namespaces labeled `gateway.scg.sh/public: "true"` can attach routes or
ListenerSets to the public Gateway. Testing and preview use wildcard DNS and
certificates. Production domains with `external: true` require external DNS
and TLS termination.

ExternalDNS manages only `scg.sh`. The [RFC2136 ExternalDNS example](external-dns-scg.skku.ac.kr/README.md)
is inactive. A DNS-01 challenge through Bindizr does not publish application
address records.
