# Monitoring

Sign in to [Grafana](https://grafana.platform.scg.sh) with GitHub via Dex.
Use **Node Overview** (home) for node health and capacity, or
**[Application Logs](#application-logs)** for workload stdout and stderr.
[GitHub team membership](#authentication) determines access. Prometheus and
Alertmanager are ClusterIP-only, with no public route.

## Metrics and capacity

Node Overview shows readiness and resource use for both Talos nodes. Edit the
[dashboard JSON](manifests/node-overview.json) in Git, not Grafana. Usage ratios
range from 0 to 1 and display as 0–100%. Network rates convert bytes to bits
and use decimal bit/s prefixes, matching the node-exporter dashboards.

`kube-prometheus-stack` keeps the default node dashboards, recording rules, and
alerts. Prometheus scrapes and evaluates rules every 60 seconds. These
[additional warnings](values.yaml) require sustained usage:

| Resource | Threshold | Duration |
| --- | --- | --- |
| CPU or memory | Above 85% | 15 minutes |
| `eno1` receive or transmit | Above 70% | 10 minutes |
| `/var/mnt/data` | Above 75% | 15 minutes |

Check alerts in Prometheus or Grafana. No external receiver is configured;
adding one requires a separate destination and Secret review.

Talos does not expose etcd, controller-manager, or scheduler metrics through the
endpoints assumed by this chart, and this cluster has no kube-proxy. Those four
scrape integrations and their unmatched alert rules are disabled rather than
left permanently unhealthy. Kubernetes API, kubelet/cAdvisor, CoreDNS, node
exporter, and kube-state-metrics monitoring remain enabled.

### Platform constraints

The `monitoring` Namespace explicitly permits privileged Pod Security because
node exporter requires host networking, the host PID namespace, and a read-only
host root mount. Restricted-policy audit and warning labels remain enabled. Only
platform-owned resources may target this Namespace; do not place application
workloads in it.

Grafana plugin preinstallation and automatic plugin updates are disabled. Its
container filesystem is read-only, and attempting to update bundled datasource
plugins can stop the running Prometheus and Loki plugin processes. Upgrade those
plugins through the pinned Grafana chart and image instead.

Prometheus runs as one replica with these storage bounds:

| Setting | Value |
| --- | --- |
| StorageClass | `local-data` |
| PVC request | `40Gi` |
| Time retention | `7d` |
| Size retention | `30GB` |

The volume is node-local, unreplicated, and retained after claim deletion. A
Prometheus Pod cannot attach that volume from the other node, so node loss can
cause monitoring downtime or data loss. The PVC request is scheduling capacity,
not a filesystem quota; Prometheus size retention provides the practical bound,
and WAL/compaction can temporarily exceed it.

Cilium Bandwidth Manager enforces the Prometheus and Grafana Pod annotations:
ingress is limited to `10M` and egress to `5M` for each Pod. The Prometheus
limits cover scrapes and datasource queries; the Grafana limits bound dashboard
traffic. They must be checked after rollout for missed scrapes or slow
dashboards. Node exporter uses the host network as required for node metrics, so
its small 60-second scrape responses are bounded indirectly by Prometheus
receiver backpressure rather than a per-Pod annotation.

## Authentication

Grafana uses Argo CD's existing Dex and GitHub connector. Authorization is
deny-by-default:

- `SystemConsultantGroup:platform` receives Grafana organization `Admin`;
- `SystemConsultantGroup:active` receives `Viewer`; and
- users in neither group are denied.

The platform rule takes precedence for members of both teams. Anonymous access,
the login form, and HTTP basic authentication are disabled. The stable chart
administrator Secret prevents Helm from generating a new password on every
render; it does not replace GitHub login.

### Bootstrap or rotate Grafana credentials

These are live platform operations. Changing encrypted values in Git alone
does not update Kubernetes Secrets.

1. With explicit approval, use `k secrets edit bootstrap` to set distinct random
   `GRAFANA_OIDC_CLIENT_SECRET` and `GRAFANA_ADMIN_PASSWORD` values. Commit only
   the SOPS-encrypted `secrets/bootstrap.yaml`, never plaintext or chart values.
1. Before Argo CD reconciles Dex and Grafana, use the authorized installation
   or initialization workflow. A fresh `k install argocd` creates the Secrets.
   On an existing cluster,
   [`k initialize monitoring`](../../../scripts/k.commands/initialize/monitoring.md)
   updates them **without a confirmation prompt**. Both pass the client secret
   through standard input to `argocd/argocd-grafana-oidc` and
   `monitoring/grafana-oidc`, and the password to `monitoring/grafana-admin`.
1. For rotation, obtain separate authorization to restart the Argo CD Dex and
   Grafana Deployments. Initialization does not restart them.

## Application logs

Grafana provisions the read-only Loki datasource and the Git-managed
[Application Logs dashboard](manifests/application-logs.json). Loki and Alloy
are separate Applications, upgraded independently of Prometheus and Grafana.

[Alloy](../alloy/README.md) collects stdout and stderr from every Pod in labeled
application namespaces, not from platform or system namespaces. No Pod label is
required. Logs are shared across Grafana users; follow the
[application logging rules](../../../applications/README.md#application-logs).
[Loki](../loki/README.md) has no public route. Browser queries go through
Grafana's server-side datasource proxy.

## Validation and operations

Local repository checks render the pinned charts and enforce retention,
storage, intervals, bandwidth annotations, internal Prometheus, Alertmanager,
and Loki exposure, Grafana routing and datasources, OAuth role mapping, the
provisioned Node Overview and Application Logs dashboards, application-only
Alloy discovery, custom capacity alerts, and the expected node scrape
integrations. They do not contact or mutate the live cluster.

After a separately authorized rollout, verify:

- Bandwidth Manager on both nodes, healthy Prometheus targets, metric series
  for `k8s` and `e2s`, and PVC binding;
- all three [Grafana authorization outcomes](#authentication); and
- no public Prometheus, Alertmanager, or Loki routes.
