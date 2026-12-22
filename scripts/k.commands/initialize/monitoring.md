# monitoring

Creates or updates Grafana's Dex client and administrator Secrets.

This changes the live cluster without prompting. On an existing cluster, run
it from the reviewed revision before Argo CD first reconciles the Dex client
and Grafana resources. A fresh `k install argocd` already does this.

## Usage

```bash
k initialize monitoring
```

## Behavior

The command creates the `argocd` and `monitoring` namespaces if needed and
writes three Secrets from encrypted `secrets/bootstrap.yaml`:

- the OIDC value to `argocd/argocd-grafana-oidc`, used by Argo CD's bundled
  Dex;
- the same OIDC value to `monitoring/grafana-oidc`, used by Grafana; and
- the administrator value to `monitoring/grafana-admin`, preventing Helm from
  generating a different password on every render.

The values reach `kubectl` through standard input, not arguments or plaintext
files. Rerunning updates all three Secrets, not the workloads. For OIDC
rotation, arrange a separately authorized restart of both the Argo CD Dex and
Grafana Deployments. Ordinary monitoring changes do not require a rerun.

## Prerequisites

- `secrets/bootstrap.yaml` is decryptable and contains distinct,
  non-placeholder `GRAFANA_OIDC_CLIENT_SECRET` and `GRAFANA_ADMIN_PASSWORD`
  values.
- The cluster is reachable through the repository kubeconfig.
