# ExternalDNS for scg.sh

ExternalDNS publishes Cloudflare records only under `scg.sh` for Gateway
HTTPRoutes, including those attached through ListenerSets. For `external: true`
production domains, the chart excludes the route from ExternalDNS. Arrange DNS
with the domain owner for these and all names outside `scg.sh`.

## Ownership and scope

The `sync` policy can delete records from Cloudflare when they are removed
from desired state. ExternalDNS tracks ownership with TXT owner ID `scg.sh`.

The [Argo CD HTTPRoute](../argocd/httproute.yaml) requests the platform
wildcard. The application chart requests the testing and preview wildcards.
The [public Gateway](../gateway/README.md#public-endpoint-placement) sets
the target, not the wildcard names.

`k install argocd` creates `external-dns/cloudflare-api-token` from encrypted
bootstrap values. The token needs zone-read and DNS-edit access for the relevant
zone. Do not put it in `values.yaml`.

## Changes

Keep the chart pin synchronized with `external-dns.version` in
[`state.yaml`](../../../state.yaml).
Review `domainFilters`, TXT ownership, source kinds, and deletion behavior before
changing this component. Inspect ExternalDNS's planned endpoint log before a
DNS migration; do not use direct provider edits as durable desired state for
records this controller owns.
