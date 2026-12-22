# Gateway API definitions

For upgrades, update `gateway-api.version` in [`state.yaml`](../../../state.yaml)
and the [Application revision](application.yaml) together. First check CRD
conversion, storage versions, and compatibility with Envoy Gateway and Cilium.
[Regenerate the application schema](../../../scripts/k.commands/render/application-schemas.md)
against the new HTTPRoute definition.

During bootstrap, `k install cilium` applies the standard Gateway API CRDs
from the official release before Argo CD can run. Once the root Application
exists, Argo CD reconciles them from the matching upstream Git tag. Envoy
Gateway, not Cilium, implements the public Gateway.
