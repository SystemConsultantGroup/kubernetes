# Public Gateway

For managed production, set [`http.domain`](../../charts/application/README.md#httpdomain)
in application metadata. The chart attaches a ListenerSet to
`gateway-system/public` for each hostname. It requests certificates only for
domains not marked `external: true`. Platform, testing, and preview routes
use shared HTTPS listeners.

## Listeners

| Listener | Hostname | Certificate |
| --- | --- | --- |
| `platform-https` | `*.platform.scg.sh` | `platform-wildcard-tls` |
| `testing-https` | `*.testing.scg.sh` | `application-wildcards-tls` |
| `preview-https` | `*.preview.scg.sh` | `application-wildcards-tls` |
| `scg-skku-passthrough` | `*.scg.skku.ac.kr` | TLS passthrough; no backend route is configured |
| `exhibition-wildcard-https` | `*.exhibition.scg.sh` | `exhibition-wildcard-tls` (restricted to `exhibition-edge`) |
| `custom-domain-http` | *(catch-all)* | Plaintext HTTP port 80 for ACME HTTP-01 and HTTPS redirect (restricted to `exhibition-edge`) |
| `custom-domain-tls` | *(catch-all)* | TLS passthrough for Caddy On-Demand TLS (restricted to `exhibition-edge`) |

cert-manager creates the shared Secrets in `gateway-system`. The passthrough
listener has no TLSRoute, publishes no wildcard DNS, and does not cover the
zone apex. Configure routing and TLS before pointing a hostname here; DNS
alone does not connect it to a backend.

## Public endpoint placement

Keep the [Gateway's DNS target](gateway.yaml) pinned to SCC while validating
E2S. The host-networked Envoy DaemonSet binds port 443 only on nodes labeled
`gateway.scg.sh/listener: "true"`. The [SCC](../../../patches/scc.yaml) and
[E2S](../../../patches/e2s.yaml) Talos patches declare that label. Argo CD does
not apply Talos patches, and the label does not control DNS publication.

1. Keep new nodes opt-in. Verify cross-node connectivity and public ingress
   before directing traffic to them.
1. If a Talos change is needed, obtain separate authorization and review every
   node's address and disk selector. From `nix develop`, a platform engineer
   can run [`k apply`](../../../scripts/k.commands/apply.md). It validates all
   configurations first, then reapplies them to **every node** in `state.yaml`
   without confirmation.
1. Confirm the E2S label and test an HTTPS hostname directly against the E2S
   address. Only after that test succeeds, remove the DNS pin in a separate
   reviewed change.

## Client network boundary

- **Testing and preview:** The [listener policies](security-policy.yaml) deny
  by default, allowing only `115.145.150.0/24` and the in-cluster PodCIDR
  `10.244.0.0/23`. Preserve these CIDRs and listener targets. The application
  chart omits rule-level policies here because they could override the listener
  restrictions.
- **Platform:** Hosts are public.
- **Production:** Public by default. Set
  [`http.allowCIDRs`](../../charts/application/README.md#httpallowcidrs) in
  application metadata for rule-level restrictions. They do not inherit the
  PodCIDR exception or isolate direct in-cluster Service traffic. Removing
  `allowCIDRs` prunes the policy and restores public access.

Envoy uses the downstream connection's remote address, not `X-Forwarded-For`
or `X-Real-IP`. A proxy or load balancer that terminates connections or uses
SNAT appears as the client, even for `external: true` domains. Allowing its
egress CIDR allows all its clients. Before filtering proxied client addresses,
require platform review of trusted proxy CIDRs or a secured PROXY-protocol
path. Never trust arbitrary forwarded headers.

On an authorized production rollout, check that each generated policy is accepted
for the expected route rule and test requests from both allowed and denied source
networks, including attempts with forged forwarding headers. Policy submission
precedes new routes but reconciliation is not atomic.

## Namespace boundary

Routes and ListenerSets can attach directly to the Gateway only from namespaces
labeled `gateway.scg.sh/public: "true"`. Managed namespaces receive this label
from their ApplicationSet. Do not broaden the selector to attach an unreviewed
route. The platform owns the `GatewayClass` and `EnvoyProxy`.

## Wasm fetch compatibility

Envoy Gateway serves HTTP Wasm modules through its internal `envoy-gateway`
Service. Envoy Gateway v1.9.1 generates this as an `envoy.cluster.dns` custom
cluster, but the v1.39.1 proxy in this IPv4-only cluster did not populate its
host. The shared proxy therefore patches `wasm_cluster` to the legacy
`STRICT_DNS` type with `V4_ONLY`; without this compatibility patch, fail-closed
Wasm filters return HTTP 503 before the application route is reached.

## Changes and diagnosis

A route must have an accepted parent, a matching listener hostname, and a valid
backend reference before it serves traffic. Check Gateway, ListenerSet, policy,
and route conditions before inspecting DNS. Verify the host-networked DaemonSet
is listening on the intended nodes; the Envoy Service is `ClusterIP`. DNS
publication and certificate issuance are separate controllers documented under
[`../external-dns-scg.sh/`](../external-dns-scg.sh/README.md) and
[`../cert-manager/`](../cert-manager/README.md).
