# Helm charts

The [application chart](application/README.md) renders all managed application
instances. Application owners should normally edit [application files](../../applications/README.md),
not the chart.

The chart owns workload defaults, resource names, routing, and per-rule access
and HTML injection policies. The [Gateway](../platform/gateway/README.md) owns
shared listeners and their access policies.

A chart change can affect every managed application. [Render locally](application/README.md#local-rendering)
and review production, testing, and preview behavior before merging. Never
apply rendered output to the live cluster for validation.
