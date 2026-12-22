# Cloudflare Tunnel connector

The `kubernetes` Cloudflare Tunnel serves `*.mysql.svc.cluster.local` privately,
not public hostnames or private CIDRs. For access, the WARP device profile
must send `cluster.local` DNS queries to Gateway, not Local Domain Fallback.

Two unprivileged connectors spread across nodes use cluster DNS and the MySQL
Service's ClusterIP. Neither needs host networking, a TUN device, or Cloudflare
Mesh privileges.

## Tunnel credential

Connectors cannot start without key `token` in
`cloudflared/cloudflared-tunnel-token`. Argo CD does not manage this Secret.
[`k install argocd`](../../../scripts/k.commands/install/argocd.md) retrieves
the tunnel token from Cloudflare using the encrypted bootstrap API token and
account and tunnel IDs in `state.yaml`. It creates or updates the Secret before
installing the root Application. Rerun it only for authorized bootstrap or
recovery. Never print or commit the tunnel token.

## Cloudflare configuration

Manage the tunnel, hostname route, and identity and port policies in the
Cloudflare account. Argo CD does not reconcile them.
