# Envoy Gateway

When upgrading, match the Helm chart and Envoy-specific CRD revisions in
[`application.yaml`](application.yaml) and the controller image in
[`values.yaml`](values.yaml) to `envoy-gateway.version` in `state.yaml`.
The separate [`gateway-api`](../gateway-api/) Application owns the upstream
Gateway API CRDs.

Envoy Gateway owns the `envoy-gateway` GatewayClass. The public
[`gateway-system/public`](../gateway/) Gateway uses that class and delegates
application listeners through Gateway API `ListenerSet` resources.

Cilium provides the CNI, kube-proxy replacement, and network policy. Keep its
Gateway API controller and Envoy DaemonSet disabled to avoid competing for the
public listeners.

Before changing the public endpoint, review the Gateway's `EnvoyProxy` for
node placement, listener exposure and source-IP behavior. Preserve the
[Wasm fetch compatibility patch](../gateway/README.md#wasm-fetch-compatibility).
