# Argo CD

For an upgrade, change `argocd.version` in [cluster state](../../../state.yaml)
and the chart revision in [the Application](application.yaml) together. Review
[shared Helm values](../../values.yaml) and merge through Git. Do not rerun the
installer for an ordinary upgrade.

## Bootstrap and ownership

[Bootstrap](../../README.md#bootstrap) installs the same pinned chart and values
before creating the root Application. This wave 3 Application then manages the
chart, namespace metadata, and public route with pruning and self-healing.

## Routing

`https://argocd.platform.scg.sh` uses the public Gateway's `platform-https`
listener. The Gateway terminates TLS with `*.platform.scg.sh` and forwards UI
and API traffic to `argocd-server` on port 80. The chart routes
`/applicationset-webhook` to a separate controller.

If the hostname changes, update the listener, HTTPRoute, Helm domain, OAuth
callbacks, and [both GitHub webhooks](../../README.md#access-and-refresh)
together. Review the Dex issuer used by Vault and Grafana as well.
