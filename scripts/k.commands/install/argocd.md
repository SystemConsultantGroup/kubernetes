# argocd

Bootstraps Argo CD and creates the repository's GitOps root.

This changes live resources without prompting. Applying the root Application
starts reconciliation from `main`, not your local working tree. For ordinary
upgrades, change desired state in Git instead of rerunning bootstrap.

## Behavior

The command:

1. creates the `argocd` namespace, GitHub OAuth and webhook Secrets, and the
   distinct Vault and Grafana Dex client Secrets;
1. creates the `monitoring` namespace and its Grafana Dex client and stable
   administrator Secrets;
1. runs `k render manifests` (or reuses the full install's render) and applies
   the pinned chart with Argo CD's server-side field manager;
1. waits for chart Jobs and Deployments, then restarts the ApplicationSet
   controller and waits for its rollout;
1. creates the cert-manager and ExternalDNS namespaces and their Cloudflare
   Secrets;
1. retrieves the configured `kubernetes` tunnel token from Cloudflare and
   creates `cloudflared/cloudflared-tunnel-token` without printing it;
1. creates the ZeroSSL EAB Secret in `cert-manager`;
1. applies [`argocd/root-application.yaml`](../../../argocd/root-application.yaml);
   and
1. removes `argocd-initial-admin-secret`.

Bootstrap values reach `kubectl` through standard input. Run on a trusted
host: the Cloudflare API token is also passed in a `curl` header argument
that may be visible in process listings.

## Usage

```bash
k install argocd
```

## Prerequisites

- `secrets/bootstrap.yaml` is decryptable and contains real values for
  `ARGOCD_GITHUB_OAUTH_CLIENT_SECRET`, `ARGOCD_GITHUB_WEBHOOK_SECRET`,
  `CLOUDFLARE_API_TOKEN`, `GRAFANA_ADMIN_PASSWORD`,
  `GRAFANA_OIDC_CLIENT_SECRET`, `VAULT_OIDC_CLIENT_SECRET`, and
  `ZEROSSL_EAB_HMAC_KEY`.
- Cilium is installed and the repository kubeconfig reaches the cluster.
- `k render manifests` can download the pinned artifacts and render the
  repository locally. The standalone command writes Secrets before rendering.
- The Cloudflare API is reachable and the token can read the tunnel token
  for the account and tunnel in `state.yaml`.
- [`argocd/values.yaml`](../../../argocd/values.yaml) and
  [`argocd/root-application.yaml`](../../../argocd/root-application.yaml) exist.

To update Grafana's OIDC and administrator Secrets on an existing cluster,
use `k initialize monitoring`.
