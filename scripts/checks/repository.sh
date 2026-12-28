#!/usr/bin/env bash
set -euo pipefail

ROOT_DIRECTORY="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
TEMPORARY_DIRECTORY="$(mktemp -d)"
cleanup() {
  rm -rf "$TEMPORARY_DIRECTORY"
}
trap cleanup EXIT
cd "$ROOT_DIRECTORY"

mapfile -t shell_sources < <(find scripts/k.commands scripts/checks -name '*.sh' -type f -print)
bash -n scripts/k scripts/k.completions "${shell_sources[@]}"
shellcheck --shell=bash --exclude=SC1090,SC2016,SC2034,SC2148 scripts/k scripts/k.completions "${shell_sources[@]}"
mapfile -t markdown_files < <(find . -name '*.md' -type f -not -path './workers/kms/node_modules/*' -print)
lychee --offline --no-progress --exclude 'working/ignored/' "${markdown_files[@]}"
(
  cd argocd/charts/application/files
  sha256sum --check envoy_html_injector.wasm.sha256
)

assert_value() {
  local state_expression="$1" manifest="$2" manifest_expression="$3" expected actual
  expected="$(yq -r "$state_expression" state.yaml)"
  actual="$(yq -r "$manifest_expression" "$manifest")"
  [[ $actual == "$expected" ]] || {
    echo "$manifest has $actual but state.yaml requires $expected" >&2
    return 1
  }
}

expected_node_nameservers=$'8.8.8.8\n8.8.4.4'
for patch in patches/*.yaml; do
  case "$(basename "$patch")" in
  cilium.yaml | worker.yaml) continue ;;
  esac

  actual_node_nameservers="$(yq eval-all -rN 'select(.kind == "ResolverConfig") | .nameservers[].address' "$patch")"
  [[ $actual_node_nameservers == "$expected_node_nameservers" ]] || {
    echo "$patch must configure only 8.8.8.8 and 8.8.4.4 as nameservers" >&2
    exit 1
  }
done

assert_value '.argocd.version' argocd/platform/argocd/application.yaml '.spec.sources[0].targetRevision'
assert_value '.cilium.version' argocd/platform/cilium/application.yaml '.spec.sources[0].targetRevision'
assert_value '.cloudflared.version' argocd/platform/cloudflared/manifests/deployment.yaml '.spec.template.spec.containers[] | select(.name == "cloudflared") | .image | split("@")[0] | sub("^.*:"; "")'
assert_value '."envoy-gateway".version' argocd/platform/envoy-gateway/application.yaml '.spec.sources[0].targetRevision | sub("^v"; "")'
assert_value '."gateway-api".version' argocd/platform/gateway-api/application.yaml '.spec.source.targetRevision | sub("^v"; "")'
assert_value '.external-secrets.version' argocd/platform/external-secrets/application.yaml '.spec.sources[0].targetRevision'
assert_value '.local-path-provisioner.revision' argocd/platform/local-path-provisioner/application.yaml '.spec.sources[0].targetRevision'
assert_value '.local-path-provisioner.helper' argocd/platform/local-path-provisioner/values.yaml '.helperImage.tag'
assert_value '.percona-operator.version' argocd/platform/percona-operator/application.yaml '.spec.sources[0].targetRevision'
assert_value '.pxc.versions.alumni' argocd/platform/mysql/manifests/clusters/alumni.yaml '.spec.pxc.image | split("@")[0] | sub("^.*:"; "") | split("-")[0]'
assert_value '.pxc.versions.central' argocd/platform/mysql/manifests/clusters/central.yaml '.spec.pxc.image | split("@")[0] | sub("^.*:"; "") | split("-")[0]'
assert_value '.reloader.chart' argocd/platform/reloader/application.yaml '.spec.sources[0].targetRevision'
assert_value '."kube-prometheus-stack".chart' argocd/platform/monitoring/application.yaml '.spec.sources[0].targetRevision'
assert_value '.loki.chart' argocd/platform/loki/application.yaml '.spec.sources[0].targetRevision'
assert_value '.alloy.chart' argocd/platform/alloy/application.yaml '.spec.sources[0].targetRevision'
assert_value '.vault.chart' argocd/platform/vault/application.yaml '.spec.sources[0].targetRevision'
assert_value '.cert-manager.version' argocd/platform/cert-manager/application.yaml '.spec.sources[0].targetRevision | sub("^v"; "")'
assert_value '.external-dns.version' argocd/platform/external-dns-scg.sh/application.yaml '.spec.sources[0].targetRevision'

for directory in argocd argocd/platform/cloudflared/manifests argocd/platform/gateway argocd/platform/mysql/manifests argocd/platform/vault/manifests argocd/platform/cert-manager/manifests argocd/platform/monitoring/manifests argocd/platform/loki/manifests argocd/platform/alloy/manifests; do
  output="$TEMPORARY_DIRECTORY/$(tr '/' '-' <<<"$directory").yaml"
  kubectl kustomize "$directory" >"$output"
done

gateway_manifests="$TEMPORARY_DIRECTORY/argocd-platform-gateway.yaml"
[[ $(yq eval-all -rN 'select(.kind == "EnvoyProxy") | .spec.provider.kubernetes.envoyDaemonSet.patch.value.spec.template.spec.hostNetwork' "$gateway_manifests") == true ]]

cert_manager_manifests="$TEMPORARY_DIRECTORY/argocd-platform-cert-manager-manifests.yaml"
bindizr_issuer='select(.kind == "ClusterIssuer" and .metadata.name == "zerossl-bindizr")'
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.solvers[0].dns01.rfc2136.nameserver" "$cert_manager_manifests") == bindizr-dns.bindizr.svc.cluster.local:53 ]]
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.solvers[0].dns01.rfc2136.protocol" "$cert_manager_manifests") == TCP ]]
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.solvers[0].selector.dnsNames[]" "$cert_manager_manifests" | sort) == $'cssys.cs.skku.ac.kr\neeegrd.skku.edu\ns-top.cs.skku.edu' ]]
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.solvers[0].dns01.cnameStrategy" "$cert_manager_manifests") == Follow ]]
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.solvers[0].dns01.rfc2136.tsigKeyName" "$cert_manager_manifests") == platform-acme ]]
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.solvers[1].dns01.rfc2136.tsigKeyName" "$cert_manager_manifests") == platform-acme ]]
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.disableAccountKeyGeneration" "$cert_manager_manifests") == true ]]
[[ $(yq eval-all -rN "$bindizr_issuer | .spec.acme.privateKeySecretRef.name" "$cert_manager_manifests") == zerossl-cloudflare-account ]]
[[ $(yq eval-all -rN 'select(.kind == "ExternalSecret" and .metadata.name == "platform-rfc2136") | .spec.data[0].remoteRef.key' "$cert_manager_manifests") == platform/cert-manager/bindizr ]]
[[ $(yq eval-all -rN 'select(.kind == "SecretStore" and .metadata.name == "cert-manager-dns") | .spec.provider.vault.auth.kubernetes.role' "$cert_manager_manifests") == cert-manager-dns ]]

monitoring_chart="$TEMPORARY_DIRECTORY/monitoring-chart.yaml"
monitoring_manifests="$TEMPORARY_DIRECTORY/argocd-platform-monitoring-manifests.yaml"
monitoring_version="$(yq -r '."kube-prometheus-stack".chart' state.yaml)"
if [[ -n ${MONITORING_CHART:-} ]]; then
  helm template monitoring "$MONITORING_CHART" \
    --include-crds \
    --namespace monitoring \
    --values argocd/platform/monitoring/values.yaml >"$monitoring_chart"
else
  helm template monitoring kube-prometheus-stack \
    --repo https://prometheus-community.github.io/helm-charts \
    --version "$monitoring_version" \
    --include-crds \
    --namespace monitoring \
    --values argocd/platform/monitoring/values.yaml >"$monitoring_chart"
fi

loki_chart="$TEMPORARY_DIRECTORY/loki-chart.yaml"
alloy_chart="$TEMPORARY_DIRECTORY/alloy-chart.yaml"
loki_manifests="$TEMPORARY_DIRECTORY/argocd-platform-loki-manifests.yaml"
alloy_manifests="$TEMPORARY_DIRECTORY/argocd-platform-alloy-manifests.yaml"
loki_version="$(yq -r '.loki.chart' state.yaml)"
alloy_version="$(yq -r '.alloy.chart' state.yaml)"
if [[ -n ${LOKI_CHART:-} ]]; then
  helm template loki "$LOKI_CHART" \
    --api-versions monitoring.coreos.com/v1/ServiceMonitor \
    --namespace loki \
    --values argocd/platform/loki/values.yaml >"$loki_chart"
else
  helm template loki loki \
    --repo https://grafana.github.io/helm-charts \
    --version "$loki_version" \
    --api-versions monitoring.coreos.com/v1/ServiceMonitor \
    --namespace loki \
    --values argocd/platform/loki/values.yaml >"$loki_chart"
fi
if [[ -n ${ALLOY_CHART:-} ]]; then
  helm template alloy "$ALLOY_CHART" \
    --namespace alloy \
    --values argocd/platform/alloy/values.yaml >"$alloy_chart"
else
  helm template alloy alloy \
    --repo https://grafana.github.io/helm-charts \
    --version "$alloy_version" \
    --namespace alloy \
    --values argocd/platform/alloy/values.yaml >"$alloy_chart"
fi

[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .metadata.labels.chart | sub("^kube-prometheus-stack-"; "")' "$monitoring_chart") == "$monitoring_version" ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.replicas' "$monitoring_chart") == 1 ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.scrapeInterval' "$monitoring_chart") == 60s ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.evaluationInterval' "$monitoring_chart") == 60s ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.retention' "$monitoring_chart") == 7d ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.retentionSize' "$monitoring_chart") == 30GB ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.storage.volumeClaimTemplate.spec.storageClassName' "$monitoring_chart") == local-data ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.storage.volumeClaimTemplate.spec.accessModes[]' "$monitoring_chart") == ReadWriteOnce ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.storage.volumeClaimTemplate.spec.resources.requests.storage' "$monitoring_chart") == 40Gi ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.podMetadata.annotations."kubernetes.io/ingress-bandwidth"' "$monitoring_chart") == 10M ]]
[[ $(yq eval-all -rN 'select(.kind == "Prometheus") | .spec.podMetadata.annotations."kubernetes.io/egress-bandwidth"' "$monitoring_chart") == 5M ]]
[[ $(yq -r '.bandwidthManager.enabled' argocd/platform/cilium/values.yaml) == true ]]

for service in monitoring-kube-prometheus-prometheus monitoring-kube-prometheus-alertmanager monitoring-grafana; do
  [[ $(SERVICE="$service" yq eval-all -rN 'select(.kind == "Service" and .metadata.name == strenv(SERVICE)) | .spec.type' "$monitoring_chart") == ClusterIP ]]
done
[[ $(yq eval-all '[select(.kind == "Namespace" and .metadata.name == "monitoring" and .metadata.labels."pod-security.kubernetes.io/enforce" == "privileged" and .metadata.labels."pod-security.kubernetes.io/audit" == "restricted" and .metadata.labels."pod-security.kubernetes.io/warn" == "restricted")] | length' "$monitoring_manifests") == 1 ]]
[[ $(yq eval-all '[select(.kind == "HTTPRoute" and .metadata.name == "grafana" and .spec.hostnames[] == "grafana.platform.scg.sh" and .spec.rules[].backendRefs[].name == "monitoring-grafana")] | length' "$monitoring_manifests") == 1 ]]
[[ $(yq eval-all '[select((.kind == "HTTPRoute" or .kind == "Ingress") and (.metadata.name | test("prometheus|alertmanager")))] | length' "$monitoring_chart" "$monitoring_manifests") == 0 ]]
[[ $(yq eval-all -rN 'select(.kind == "StatefulSet" and .metadata.name == "loki") | .metadata.labels."helm.sh/chart" | sub("^loki-"; "")' "$loki_chart") == "$loki_version" ]]
[[ $(yq eval-all -rN 'select(.kind == "StatefulSet" and .metadata.name == "loki") | .spec.replicas' "$loki_chart") == 1 ]]
[[ $(yq eval-all -rN 'select(.kind == "StatefulSet" and .metadata.name == "loki") | .spec.template.spec.securityContext.seccompProfile.type' "$loki_chart") == RuntimeDefault ]]
[[ $(yq -r '.singleBinary.persistence.enableStatefulSetAutoDeletePVC' argocd/platform/loki/values.yaml) == false ]]
[[ $(yq -r '.singleBinary.persistence.whenDeleted' argocd/platform/loki/values.yaml) == Retain ]]
[[ $(yq -r '.singleBinary.persistence.whenScaled' argocd/platform/loki/values.yaml) == Retain ]]
[[ $(yq eval-all -rN 'select(.kind == "StatefulSet" and .metadata.name == "loki") | .spec.persistentVolumeClaimRetentionPolicy // "retained-by-kubernetes-default"' "$loki_chart") == retained-by-kubernetes-default ]]
[[ $(yq eval-all -rN 'select(.kind == "StatefulSet" and .metadata.name == "loki") | .spec.volumeClaimTemplates[0].spec.storageClassName' "$loki_chart") == local-data ]]
[[ $(yq eval-all -rN 'select(.kind == "StatefulSet" and .metadata.name == "loki") | .spec.volumeClaimTemplates[0].spec.resources.requests.storage' "$loki_chart") == 40Gi ]]
[[ $(yq eval-all '[select(.kind == "StatefulSet")] | length' "$loki_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "Deployment" or .kind == "DaemonSet")] | length' "$loki_chart") == 0 ]]
[[ $(yq eval-all '[select(.kind == "Service" and .metadata.name == "loki" and .spec.type == "ClusterIP")] | length' "$loki_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "Ingress" or .kind == "HTTPRoute")] | length' "$loki_chart" "$loki_manifests") == 0 ]]
[[ $(yq eval-all '[select(.kind == "ServiceMonitor" and .metadata.name == "loki" and .metadata.labels.release == "monitoring")] | length' "$loki_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "NetworkPolicy" and .metadata.name == "loki-ingress") | .spec.ingress[].from[].namespaceSelector.matchLabels."kubernetes.io/metadata.name" | select(. == "loki" or . == "alloy" or . == "monitoring")] | length' "$loki_manifests") == 3 ]]
loki_config="$(yq eval-all -rN 'select(.kind == "ConfigMap" and .metadata.name == "loki") | .data."config.yaml"' "$loki_chart")"
[[ $(yq -r '.auth_enabled' <<<"$loki_config") == false ]]
[[ $(yq -r '.common.replication_factor' <<<"$loki_config") == 1 ]]
[[ $(yq -r '.schema_config.configs[0].store' <<<"$loki_config") == tsdb ]]
[[ $(yq -r '.schema_config.configs[0].object_store' <<<"$loki_config") == filesystem ]]
[[ $(yq -r '.schema_config.configs[0].schema' <<<"$loki_config") == v13 ]]
[[ $(yq -r '.schema_config.configs[0].index.period' <<<"$loki_config") == 24h ]]
[[ $(yq -r '.limits_config.retention_period' <<<"$loki_config") == 168h ]]
[[ $(yq -r '.compactor.retention_enabled' <<<"$loki_config") == true ]]
[[ $(yq -r '.compactor.delete_request_store' <<<"$loki_config") == filesystem ]]

[[ $(yq eval-all -rN 'select(.kind == "DaemonSet" and .metadata.name == "alloy") | .metadata.labels."helm.sh/chart" | sub("^alloy-"; "")' "$alloy_chart") == "$alloy_version" ]]
[[ $(yq eval-all '[select(.kind == "Deployment" or .kind == "StatefulSet")] | length' "$alloy_chart") == 0 ]]
[[ $(yq eval-all '[select(.kind == "Service" and .metadata.name == "alloy" and .spec.type == "ClusterIP")] | length' "$alloy_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "ServiceMonitor" and .metadata.name == "alloy" and .metadata.labels.release == "monitoring")] | length' "$alloy_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "ClusterRole" or .kind == "ClusterRoleBinding")] | length' "$alloy_chart") == 0 ]]
[[ $(yq eval-all '[select(.kind == "ClusterRole" and .metadata.name == "alloy-application-logs") | .rules[] | select((.resources | sort | join(",")) == "namespaces,pods,pods/log" and (.verbs | sort | join(",")) == "get,list,watch")] | length' "$alloy_manifests") == 1 ]]
alloy_config="$(yq eval-all -rN 'select(.kind == "ConfigMap" and .metadata.name == "alloy") | .data."config.alloy"' "$alloy_chart")"
grep -qF 'field = "spec.nodeName="' <<<"$alloy_config"
grep -qF 'namespace = true' <<<"$alloy_config"
grep -qF '__meta_kubernetes_namespace_label_platform_scg_sh_application' <<<"$alloy_config"
grep -qF '__meta_kubernetes_namespace_label_platform_scg_sh_instance_type' <<<"$alloy_config"
grep -qF 'regex         = "[^;]+;(production|testing|preview|custom)"' <<<"$alloy_config"
grep -qF 'url = "http://loki.loki.svc.cluster.local:3100/loki/api/v1/push"' <<<"$alloy_config"
if grep -Eq '(^|[^a-z])(secret|configmap)s?([^a-z]|$)' <<<"$(yq eval-all -rN 'select(.kind == "ClusterRole" and .metadata.name == "alloy-application-logs") | .rules[].resources[]' "$alloy_manifests")"; then
  echo "Alloy application-log RBAC must not read Secrets or ConfigMaps" >&2
  exit 1
fi

for monitor in monitoring-prometheus-node-exporter monitoring-kube-prometheus-kubelet; do
  [[ $(MONITOR="$monitor" yq eval-all '[select(.kind == "ServiceMonitor" and .metadata.name == strenv(MONITOR))] | length' "$monitoring_chart") == 1 ]]
done
for monitor in monitoring-kube-prometheus-coredns monitoring-kube-prometheus-apiserver; do
  [[ $(MONITOR="$monitor" yq eval-all '[select(.kind == "ServiceMonitor" and .metadata.name == strenv(MONITOR))] | length' "$monitoring_chart") == 1 ]]
done
[[ $(yq eval-all '[select(.kind == "ServiceMonitor" and (.metadata.name | test("etcd|controller-manager|kube-proxy|scheduler")))] | length' "$monitoring_chart") == 0 ]]
[[ $(yq eval-all '[select(.kind == "PrometheusRule" and .metadata.name == "monitoring-kube-prometheus-node-capacity") | .spec.groups[].rules[] | select(.alert == "NodeCpuUsageHigh" or .alert == "NodeMemoryUsageHigh" or .alert == "NodeNetworkReceiveUsageHigh" or .alert == "NodeNetworkTransmitUsageHigh" or .alert == "NodeDataFilesystemUsageHigh")] | length' "$monitoring_chart") == 5 ]]
[[ $(yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == "monitoring-grafana") | .spec.template.metadata.annotations."kubernetes.io/ingress-bandwidth"' "$monitoring_chart") == 10M ]]
[[ $(yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == "monitoring-grafana") | .spec.template.metadata.annotations."kubernetes.io/egress-bandwidth"' "$monitoring_chart") == 5M ]]
[[ $(yq eval-all '[select(.kind == "Deployment" and .metadata.name == "monitoring-grafana") | .spec.template.spec.containers[] | select(.name == "grafana") | .env[] | select(.name == "GF_PLUGINS_PREINSTALL_DISABLED" and .value == "true")] | length' "$monitoring_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "Deployment" and .metadata.name == "monitoring-grafana") | .spec.template.spec.containers[] | select(.name == "grafana") | .env[] | select(.name == "GF_PLUGINS_PREINSTALL_AUTO_UPDATE" and .value == "false")] | length' "$monitoring_chart") == 1 ]]

grafana_ini="$(yq eval-all -rN 'select(.kind == "ConfigMap" and .metadata.name == "monitoring-grafana") | .data."grafana.ini"' "$monitoring_chart")"
grep -qxF 'enabled = false' <<<"$(sed -n '/^\[auth.anonymous\]$/,/^\[/p' <<<"$grafana_ini" | head -n 2 | tail -n 1)"
grep -qxF 'enabled = false' <<<"$(sed -n '/^\[auth.basic\]$/,/^\[/p' <<<"$grafana_ini" | head -n 2 | tail -n 1)"
grep -qF 'disable_login_form = true' <<<"$grafana_ini"
grep -qF '[auth.generic_oauth]' <<<"$grafana_ini"
grep -qF 'enabled = true' <<<"$(sed -n '/^\[auth.generic_oauth\]$/,/^\[/p' <<<"$grafana_ini")"
grep -qF 'client_id = grafana' <<<"$grafana_ini"
grep -qF 'role_attribute_strict = true' <<<"$grafana_ini"
grep -qF "role_attribute_path = contains(groups[*], 'SystemConsultantGroup:platform') && 'Admin' || contains(groups[*], 'SystemConsultantGroup:active') && 'Viewer' || ''" <<<"$grafana_ini"
grep -qF 'default_home_dashboard_path = /tmp/dashboards/node-overview.json' <<<"$grafana_ini"
[[ $(yq eval-all '[select(.kind == "ConfigMap" and .metadata.name == "monitoring-grafana-node-overview" and .metadata.namespace == "monitoring" and .metadata.labels.grafana_dashboard == "1" and (.data | has("node-overview.json")))] | length' "$monitoring_manifests") == 1 ]]
node_dashboard="$(yq eval-all -rN 'select(.kind == "ConfigMap" and .metadata.name == "monitoring-grafana-node-overview") | .data."node-overview.json"' "$monitoring_manifests")"
[[ $(yq -r '.title' <<<"$node_dashboard") == "Node Overview" ]]
[[ $(yq -r '[.panels[] | select(.title == "Node readiness" or .title == "CPU usage by node" or .title == "Memory usage by node" or .title == "Network throughput by node" or .title == "Data filesystem usage by node")] | length' <<<"$node_dashboard") == 5 ]]
[[ $(yq -r '[.panels[] | select(.title == "Node readiness" and .fieldConfig.defaults.unit == "none")] | length' <<<"$node_dashboard") == 1 ]]
[[ $(yq -r '[.panels[] | select(.title == "Cluster CPU" or .title == "Cluster memory" or .title == "Data filesystem" or .title == "CPU usage by node" or .title == "Memory usage by node" or .title == "Data filesystem usage by node") | select(.fieldConfig.defaults.unit == "percentunit" and .fieldConfig.defaults.min == 0 and .fieldConfig.defaults.max == 1)] | length' <<<"$node_dashboard") == 6 ]]
[[ $(yq -r '[.panels[] | select(.fieldConfig.defaults.unit == "percentunit") | .targets[].expr | select(test("^100 \\*"))] | length' <<<"$node_dashboard") == 0 ]]
[[ $(yq -r '[.panels[] | select(.title == "Network throughput by node" and .fieldConfig.defaults.unit == "bps") | .targets[].expr | select(test("^8 \\* sum by \\(instance\\) \\(rate\\(node_network_(receive|transmit)_bytes_total"))] | length' <<<"$node_dashboard") == 2 ]]
[[ $(yq eval-all '[select(.kind == "ConfigMap" and .metadata.name == "monitoring-grafana-application-logs" and .metadata.namespace == "monitoring" and .metadata.labels.grafana_dashboard == "1" and (.data | has("application-logs.json")))] | length' "$monitoring_manifests") == 1 ]]
application_logs_dashboard="$(yq eval-all -rN 'select(.kind == "ConfigMap" and .metadata.name == "monitoring-grafana-application-logs") | .data."application-logs.json"' "$monitoring_manifests")"
[[ $(yq -r '.title' <<<"$application_logs_dashboard") == "Application Logs" ]]
[[ $(yq -r '[.panels[] | select(.title == "Log volume by workload" or .title == "Application logs")] | length' <<<"$application_logs_dashboard") == 2 ]]
[[ $(yq -r '[.templating.list[].name | select(. == "application" or . == "instance_type" or . == "workload" or . == "pod" or . == "container" or . == "search")] | length' <<<"$application_logs_dashboard") == 6 ]]
grafana_datasources="$(yq eval-all -rN 'select(.kind == "ConfigMap" and .metadata.name == "monitoring-kube-prometheus-grafana-datasource") | .data."datasource.yaml"' "$monitoring_chart")"
[[ $(yq '[.datasources[] | select(.name == "Loki" and .uid == "loki" and .type == "loki" and .access == "proxy" and .url == "http://loki.loki.svc.cluster.local:3100" and .isDefault == false and .editable == false)] | length' <<<"$grafana_datasources") == 1 ]]
if grep -qF 'client_secret =' <<<"$grafana_ini"; then
  echo "Grafana OAuth client secret was rendered into grafana.ini" >&2
  exit 1
fi
[[ $(yq eval-all '[select(.kind == "Deployment" and .metadata.name == "monitoring-grafana") | .spec.template.spec.containers[] | select(.name == "grafana") | .env[] | select(.name == "GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET" and .valueFrom.secretKeyRef.name == "grafana-oidc" and .valueFrom.secretKeyRef.key == "oidc.clientSecret")] | length' "$monitoring_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "Deployment" and .metadata.name == "monitoring-grafana") | .spec.template.spec.containers[] | select(.name == "grafana") | .env[] | select(.name == "GF_SECURITY_ADMIN_USER" and .valueFrom.secretKeyRef.name == "grafana-admin" and .valueFrom.secretKeyRef.key == "admin-user")] | length' "$monitoring_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "Deployment" and .metadata.name == "monitoring-grafana") | .spec.template.spec.containers[] | select(.name == "grafana") | .env[] | select(.name == "GF_SECURITY_ADMIN_PASSWORD" and .valueFrom.secretKeyRef.name == "grafana-admin" and .valueFrom.secretKeyRef.key == "admin-password")] | length' "$monitoring_chart") == 1 ]]
[[ $(yq eval-all '[select(.kind == "Secret" and .metadata.name == "monitoring-grafana")] | length' "$monitoring_chart") == 0 ]]
[[ $(yq -r '.configs.cm."dex.config" | from_yaml | .staticClients[] | select(.id == "grafana") | .redirectURIs[0]' argocd/values.yaml) == https://grafana.platform.scg.sh/login/generic_oauth ]]
[[ $(yq -r '.configs.cm."dex.config" | from_yaml | .staticClients[] | select(.id == "grafana") | .secret' argocd/values.yaml) == '$argocd-grafana-oidc:oidc.clientSecret' ]]
grep -q '^GRAFANA_ADMIN_PASSWORD: ENC\[' secrets/bootstrap.yaml
grep -q '^GRAFANA_OIDC_CLIENT_SECRET: ENC\[' secrets/bootstrap.yaml
grep -q 'read_bootstrap_secret GRAFANA_ADMIN_PASSWORD' scripts/k
grep -q 'read_bootstrap_secret GRAFANA_OIDC_CLIENT_SECRET' scripts/k
grep -q 'materialize_grafana_secrets' scripts/k.commands/install/argocd.sh
grep -q 'materialize_grafana_secrets' scripts/k.commands/initialize/monitoring.sh
[[ $(yq eval-all '[select(.kind == "AppProject" and .metadata.name == "platform") | .spec.sourceRepos[] | select(. == "https://prometheus-community.github.io/helm-charts")] | length' argocd/projects/platform.yaml) == 1 ]]
[[ $(yq eval-all '[select(.kind == "AppProject" and .metadata.name == "platform") | .spec.sourceRepos[] | select(. == "https://grafana.github.io/helm-charts")] | length' argocd/projects/platform.yaml) == 1 ]]
[[ $(yq eval-all '[select(.kind == "Application" and .metadata.name == "monitoring" and .spec.syncPolicy.syncOptions[] == "ServerSideApply=true")] | length' "$TEMPORARY_DIRECTORY/argocd.yaml") == 1 ]]
[[ $(yq eval-all '[select(.kind == "Application" and (.metadata.name == "loki" or .metadata.name == "alloy") and .spec.syncPolicy.automated.prune == true and .spec.syncPolicy.automated.selfHeal == true)] | length' "$TEMPORARY_DIRECTORY/argocd.yaml") == 2 ]]
[[ $(yq eval-all '[select(.kind == "ApplicationSet") | select(.spec.template.spec.syncPolicy.managedNamespaceMetadata.labels."platform.scg.sh/application" != null and .spec.template.spec.syncPolicy.managedNamespaceMetadata.labels."platform.scg.sh/instance-type" != null)] | length' argocd/application-sets/*.yaml) == 3 ]]

validate_custom_render() {
  local output="$1" application="$2" resource_kind resource_namespace resource_name namespace_application namespace_instance_type
  while IFS=$'\t' read -r resource_kind resource_namespace resource_name namespace_application namespace_instance_type; do
    if [[ $resource_kind == Namespace ]]; then
      if [[ $resource_name != "$application" ]]; then
        echo "Custom application $application declares namespace $resource_name" >&2
        return 1
      fi
      if [[ $namespace_application != "$application" || $namespace_instance_type != custom ]]; then
        echo "Custom application $application must preserve its application Namespace labels" >&2
        return 1
      fi
    fi
    if [[ $resource_namespace != - && $resource_namespace != "$application" ]]; then
      echo "Custom application $application targets namespace $resource_namespace" >&2
      return 1
    fi
  done < <(yq eval -r '[.kind // "-", .metadata.namespace // "-", .metadata.name // "-", .metadata.labels."platform.scg.sh/application" // "-", .metadata.labels."platform.scg.sh/instance-type" // "-"] | @tsv' "$output")
}

validate_render() {
  local output="$1" release="$2" resources duplicate resource_kind resource_namespace resource_name hostname hostname_label
  shift 2
  helm template "$release" argocd/charts/application --namespace "$release" "$@" >"$output"
  # A non-empty namespace placeholder prevents Bash's whitespace IFS from
  # shifting the name into the namespace column and skipping length checks.
  resources="$(yq eval -r '[.kind // "", .metadata.namespace // "-", .metadata.name // ""] | @tsv' "$output")"
  duplicate="$(sort <<<"$resources" | uniq -d)"
  [[ -z $duplicate ]] || {
    echo "Duplicate rendered resources in $release:" >&2
    printf '%s\n' "$duplicate" >&2
    return 1
  }
  while IFS=$'\t' read -r resource_kind resource_namespace resource_name; do
    [[ ${#resource_name} -le 63 ]] || {
      echo "Oversized rendered resource name in $release: $resource_kind/$resource_name" >&2
      return 1
    }
  done <<<"$resources"
  while IFS= read -r hostname; do
    hostname_label="${hostname%%.*}"
    [[ -z $hostname || ${#hostname_label} -le 63 ]] || {
      echo "Oversized rendered hostname label in $release: $hostname" >&2
      return 1
    }
  done < <(yq eval-all -rN 'select(.kind == "HTTPRoute") | .spec.hostnames[]?' "$output")
}

# Exercise multiple Vault-backed workloads; separators must survive whitespace trimming.
alumni_private_metadata="$TEMPORARY_DIRECTORY/alumni-private-meta.yaml"
yq 'del(.[].http.domain, .[].http.certificateIssuer)' applications/alumni/meta.yaml >"$alumni_private_metadata"
alumni_args=(
  --values applications/alumni/instances/production.yaml
  --set-string _context.application=alumni
  --set-string _context.instance.type=production
  --set _context.secrets.enabled=true
  --set-string _context.secrets.server=https://vault.platform.scg.sh
  --set-json '_context.productionCertificatesOnly=[]'
)
alumni_render="$TEMPORARY_DIRECTORY/alumni-private.yaml"
validate_render "$alumni_render" alumni-production --values "$alumni_private_metadata" "${alumni_args[@]}"
[[ $(yq eval-all '[select(.kind == "ExternalSecret")] | length' "$alumni_render") == 3 ]]
[[ $(yq eval-all '[select(.kind == "Deployment")] | length' "$alumni_render") == 3 ]]
[[ $(yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == "alumni-be") | .spec.template.spec.containers[0].env[] | select(.name == "JAVA_TOOL_OPTIONS") | .value' "$alumni_render") == '-Xms128m -Xmx512m' ]]
for workload in user admin be; do
  [[ $(WORKLOAD="alumni-$workload" yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == strenv(WORKLOAD)) | .spec.strategy.type' "$alumni_render") == RollingUpdate ]]
  [[ $(WORKLOAD="alumni-$workload" yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == strenv(WORKLOAD)) | .spec.strategy.rollingUpdate.maxUnavailable' "$alumni_render") == 0 ]]
  [[ $(WORKLOAD="alumni-$workload" yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == strenv(WORKLOAD)) | .spec.strategy.rollingUpdate.maxSurge' "$alumni_render") == 1 ]]
  [[ $(WORKLOAD="alumni-$workload" yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == strenv(WORKLOAD)) | .spec.template.spec.containers[0].lifecycle.preStop.sleep.seconds' "$alumni_render") == 5 ]]
done
alumni_recreate_render="$TEMPORARY_DIRECTORY/alumni-recreate.yaml"
validate_render "$alumni_recreate_render" alumni-production --values "$alumni_private_metadata" "${alumni_args[@]}" --set-string be.deploymentStrategy=Recreate
[[ $(yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == "alumni-be") | .spec.strategy.type' "$alumni_recreate_render") == Recreate ]]
[[ $(yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == "alumni-be") | .spec.strategy | has("rollingUpdate")' "$alumni_recreate_render") == false ]]
[[ $(yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == "alumni-be") | .spec.template.spec.containers[0] | has("lifecycle")' "$alumni_recreate_render") == false ]]
if helm template alumni-production argocd/charts/application --values "$alumni_private_metadata" "${alumni_args[@]}" --set-string be.deploymentStrategy=Invalid >/dev/null 2>&1; then
  echo "Invalid deployment strategy was accepted" >&2
  exit 1
fi
[[ $(yq eval-all '[select(.kind == "HTTPRoute" or .kind == "Ingress")] | length' "$alumni_render") == 0 ]]

alumni_public_render="$TEMPORARY_DIRECTORY/alumni-public.yaml"
validate_render "$alumni_public_render" alumni-production --values applications/alumni/meta.yaml "${alumni_args[@]}"
for kind in HTTPRoute ListenerSet Certificate; do
  [[ $(KIND="$kind" yq eval-all '[select(.kind == strenv(KIND))] | length' "$alumni_public_render") == 3 ]]
done
[[ $(yq eval-all -rN 'select(.kind == "Certificate") | .spec.issuerRef.name' "$alumni_public_render" | sort -u) == zerossl-bindizr ]]
for hostname in alumni.scg.skku.ac.kr admin.alumni.scg.skku.ac.kr api.alumni.scg.skku.ac.kr; do
  [[ $(ALUMNI_DOMAIN="$hostname" yq eval-all -rN 'select(.kind == "HTTPRoute" and .spec.hostnames[0] == strenv(ALUMNI_DOMAIN)) | .spec.hostnames[0]' "$alumni_public_render") == "$hostname" ]]
done
[[ $(yq eval-all -rN 'select(.kind == "Deployment" and .metadata.name == "alumni-be") | .spec.template.spec.containers[0].env[] | select(.name == "SPRING_PROFILES_ACTIVE") | .value' "$alumni_public_render") == prod ]]

for application_directory in applications/*; do
  [[ -d $application_directory ]] || continue
  application="${application_directory##*/}"
  [[ $application =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ && ${#application} -le 63 ]] || {
    echo "Invalid application name: $application" >&2
    exit 1
  }
  metadata="$application_directory/meta.yaml"
  customization="$application_directory/kustomization.yaml"
  if [[ -f $metadata && -f $customization ]]; then
    echo "$application mixes managed and custom modes" >&2
    exit 1
  fi
  if [[ -f $customization ]]; then
    [[ ! -d $application_directory/instances ]] || {
      echo "$application mixes custom mode with managed instances" >&2
      exit 1
    }
    custom_output="$TEMPORARY_DIRECTORY/$application-custom.yaml"
    kubectl kustomize "$application_directory" >"$custom_output"
    validate_custom_render "$custom_output" "$application"
    continue
  fi
  [[ -f $metadata && -f $application_directory/instances/production.yaml ]] || {
    echo "$application is missing its managed metadata or production lock" >&2
    exit 1
  }
  metadata_workloads="$(yq -r 'keys | .[]' "$metadata" | sort)"
  while IFS= read -r workload; do
    [[ $workload =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ && ${#workload} -le 63 ]] || {
      echo "Invalid workload name in $metadata: $workload" >&2
      exit 1
    }
    if [[ $(yq -r ".\"$workload\" | has(\"source\") or has(\"image\")" "$metadata") == true ]]; then
      echo "Runtime locks belong in instances, not $metadata" >&2
      exit 1
    fi
  done <<<"$metadata_workloads"
  for instance in production testing; do
    lock="$application_directory/instances/$instance.yaml"
    [[ -f $lock ]] || continue
    lock_workloads="$(yq -r 'keys | .[]' "$lock" | sort)"
    [[ $lock_workloads == "$metadata_workloads" ]] || {
      echo "$lock does not contain exactly the workloads from $metadata" >&2
      exit 1
    }
    while IFS= read -r workload; do
      lock_fields="$(yq -r ".\"$workload\" | keys | .[]" "$lock" | sort)"
      [[ $lock_fields == $'image\nsource' ]] || {
        echo "$lock may contain only source and image for $workload" >&2
        exit 1
      }
    done <<<"$metadata_workloads"
    identity="$application-$instance"
    ((${#identity} <= 63)) || {
      echo "Generated Application name exceeds 63 characters: $identity" >&2
      exit 1
    }
    validate_render "$TEMPORARY_DIRECTORY/$identity.yaml" "$identity" --values "$metadata" --values "$lock" --set "_context.application=$application" --set "_context.instance.type=$instance"
    if [[ $instance == production ]]; then
      platform_acme_grants="argocd/platform/cert-manager/platform-acme-grants.yaml"
      bindizr_hosts="$(yq eval-all -rN 'select(.kind == "Certificate" and .spec.issuerRef.name == "zerossl-bindizr") | .spec.dnsNames[]' "$TEMPORARY_DIRECTORY/$identity.yaml" | sort -u)"
      while IFS= read -r hostname; do
        [[ -n $hostname ]] || continue
        grant_zone="$(HOST="$hostname" yq -r '.[strenv(HOST)].zone // ""' "$platform_acme_grants")"
        grant_pattern="$(HOST="$hostname" yq -r '.[strenv(HOST)].pattern // ""' "$platform_acme_grants")"
        [[ -n $grant_zone && -n $grant_pattern && $grant_pattern != *'*'* ]] || {
          echo "$identity uses zerossl-bindizr for $hostname without an exact grant entry in $platform_acme_grants" >&2
          exit 1
        }
        [[ $grant_zone == scg.skku.ac.kr || $grant_zone == icc.skku.ac.kr ]] || {
          echo "Unexpected Bindizr zone $grant_zone for $hostname in $platform_acme_grants" >&2
          exit 1
        }
        for direct_zone in scg.skku.ac.kr icc.skku.ac.kr; do
          if [[ $hostname == "$direct_zone" ]]; then
            [[ $grant_zone == "$direct_zone" && $grant_pattern == _acme-challenge ]] || {
              echo "Grant mismatch for apex $hostname in $platform_acme_grants" >&2
              exit 1
            }
          elif [[ $hostname == *".$direct_zone" ]]; then
            expected_pattern="_acme-challenge.${hostname%."$direct_zone"}"
            [[ $grant_zone == "$direct_zone" && $grant_pattern == "$expected_pattern" ]] || {
              echo "Grant mismatch for $hostname in $platform_acme_grants (expected $direct_zone / $expected_pattern)" >&2
              exit 1
            }
          fi
        done
      done <<<"$bindizr_hosts"
    fi
  done
  while IFS= read -r lock; do
    workload="$(basename "$(dirname "$lock")")"
    pull_request="$(basename "$lock" .yaml)"
    grep -qxF "$workload" <<<"$metadata_workloads" || {
      echo "$lock references unknown workload $workload" >&2
      exit 1
    }
    [[ $pull_request =~ ^[1-9][0-9]*$ ]] || {
      echo "Invalid pull request filename: $lock" >&2
      exit 1
    }
    lock_fields="$(yq -r 'keys | .[]' "$lock" | sort)"
    [[ $lock_fields == $'image\nsource' ]] || {
      echo "$lock may contain only source and image" >&2
      exit 1
    }
    identity="$application-preview-$workload-$pull_request"
    ((${#identity} <= 63)) || {
      echo "Generated preview identity exceeds 63 characters: $identity" >&2
      exit 1
    }
    preview_values="$TEMPORARY_DIRECTORY/preview-values.yaml"
    yq -n "._context.application = \"$application\" | ._context.instance.type = \"preview\" | ._context.instance.workload = \"$workload\" | ._context.instance.pullRequest = $pull_request | .\"$workload\" = load(\"$lock\")" >"$preview_values"
    validate_render "$TEMPORARY_DIRECTORY/$identity.yaml" "$identity" --values "$metadata" --values "$preview_values"
  done < <(find "$application_directory/instances/preview" -mindepth 2 -maxdepth 2 -name '*.yaml' -type f 2>/dev/null | sort)
done

[[ $(yq eval-all -rN 'select(.kind == "Certificate") | .spec.issuerRef.name' "$TEMPORARY_DIRECTORY/example-production.yaml" | sort -u) == zerossl-cloudflare ]]

exhibition_render="$TEMPORARY_DIRECTORY/exhibition-production.yaml"
[[ $(yq eval-all -rN 'select(.kind == "Certificate" and .spec.dnsNames[0] == "eeegrd.skku.edu") | .spec.issuerRef.name' "$exhibition_render") == zerossl-bindizr ]]
[[ $(yq eval-all -rN 'select(.kind == "ListenerSet" and .spec.listeners[0].hostname == "eeegrd.skku.edu") | .spec.listeners[0].protocol' "$exhibition_render") == HTTPS ]]
[[ $(yq eval-all -rN 'select(.kind == "ListenerSet" and .spec.listeners[0].hostname == "eeegrd.skku.edu") | .spec.listeners[0].port' "$exhibition_render") == 443 ]]
[[ $(yq eval-all -rN 'select(.kind == "Certificate" and .spec.dnsNames[0] == "exhibition.scg.sh") | .spec.issuerRef.name' "$exhibition_render") == zerossl-cloudflare ]]

synthetic_values="$TEMPORARY_DIRECTORY/long-names.yaml"
cat >"$synthetic_values" <<'EOF'
_context:
  application: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  instance:
    type: production
sharedprefix-one:
  source:
    repository: https://github.com/example/example.git
    revision: 0123456789abcdef0123456789abcdef01234567
  image: example.org/example/example@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
sharedprefix-two:
  source:
    repository: https://github.com/example/example.git
    revision: 0123456789abcdef0123456789abcdef01234567
  image: example.org/example/example@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
EOF
validate_render "$TEMPORARY_DIRECTORY/long-names-rendered.yaml" long-names --values "$synthetic_values"

injector_values="$TEMPORARY_DIRECTORY/html-injector.yaml"
cat >"$injector_values" <<'EOF'
_context:
  application: injector-test
  instance:
    type: production
web:
  http:
    port: 8080
    domain: injector.example.org
    inject: '<script src="/notice.js" defer></script>'
  source:
    repository: https://github.com/example/example.git
    revision: 0123456789abcdef0123456789abcdef01234567
  image: example.org/example/example@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
EOF
injector_output="$TEMPORARY_DIRECTORY/html-injector-rendered.yaml"
validate_render "$injector_output" injector-test --values "$injector_values"
[[ $(yq eval-all -r 'select(.kind == "HTTPRoute") | .spec.rules[].backendRefs[].name' "$injector_output") == injector-test-web ]]
[[ $(yq eval-all -r 'select(.kind == "Service" and .metadata.name == "injector-test-web") | .spec.ports[0].targetPort' "$injector_output") == http ]]
[[ $(yq eval-all -r 'select(.kind == "EnvoyExtensionPolicy") | .spec.targetRefs[0].sectionName' "$injector_output") == injector-test-web-1 ]]
[[ $(yq eval-all -r 'select(.kind == "EnvoyExtensionPolicy") | .spec.wasm[0].config' "$injector_output") == '<script src="/notice.js" defer></script>' ]]

# Production CIDR access: exercise the same Helm/schema path used by Argo CD.
access_base="$TEMPORARY_DIRECTORY/access-base.yaml"
access_values="$TEMPORARY_DIRECTORY/access-values.yaml"
access_output="$TEMPORARY_DIRECTORY/access-rendered.yaml"
cat >"$access_base" <<'EOF'
_context:
  application: access
  instance:
    type: production
web:
  http:
    port: 8080
    domain:
      - shop.example.org
      - name: external.example.org
        external: true
    rules:
      - name: api
        matches:
          - path:
              type: PathPrefix
              value: /api
        backendRefs:
          - name: api
      - name: web
api:
  http:
    port: 9000
    allowCIDRs:
      - 115.145.150.0/24
    inject: '<script src="/notice.js" defer></script>'
admin:
  http:
    port: 8080
    domain: admin.example.org
    allowCIDRs:
      - 203.0.113.10/32
EOF
# Reuse the synthetic immutable lock without coupling the fixture to a live app.
LOCK="$injector_values" yq -i '
  .web.source = load(strenv(LOCK)).web.source |
  .web.image = load(strenv(LOCK)).web.image |
  .api.source = .web.source | .api.image = .web.image |
  .admin.source = .web.source | .admin.image = .web.image
' "$access_base"

render_access() {
  validate_render "$access_output" access-production --values "$access_values" "$@"
}

assert_access_count() {
  local expected="$1" actual
  actual="$(yq eval-all '[select(.kind == "SecurityPolicy")] | length' "$access_output")"
  [[ $actual == "$expected" ]] || {
    echo "Expected $expected access policies, got $actual" >&2
    return 1
  }
}

reject_access() {
  local expected="$1"
  shift
  if helm template access-production argocd/charts/application --namespace access-production --values "$access_values" "$@" >"$access_output" 2>"$TEMPORARY_DIRECTORY/access-error"; then
    echo "Expected access validation to fail: $expected $*" >&2
    return 1
  fi
  grep -qF "$expected" "$TEMPORARY_DIRECTORY/access-error" || {
    cat "$TEMPORARY_DIRECTORY/access-error" >&2
    return 1
  }
}

cp "$access_base" "$access_values"
render_access
assert_access_count 3
# Two domains targeting api share its list; the independent admin has its own.
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .spec.targetRefs[0].sectionName' "$access_output" | sort) == $'access-admin-1\napi\napi' ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy" and .spec.targetRefs[0].sectionName == "api") | .spec.authorization.rules[0].principal.clientCIDRs | join(",")' "$access_output" | sort -u) == '115.145.150.0/24' ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy" and .spec.targetRefs[0].sectionName == "access-admin-1") | .spec.authorization.rules[0].principal.clientCIDRs[]' "$access_output") == '203.0.113.10/32' ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .spec.authorization.defaultAction' "$access_output" | sort -u) == Deny ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .spec.authorization.rules[].action' "$access_output" | sort -u) == Allow ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .metadata.annotations."argocd.argoproj.io/sync-wave"' "$access_output" | sort -u) == -1 ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .spec.targetRefs[0].kind' "$access_output" | sort -u) == HTTPRoute ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .spec.targetRefs[0].group' "$access_output" | sort -u) == gateway.networking.k8s.io ]]
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .apiVersion' "$access_output" | sort -u) == gateway.envoyproxy.io/v1alpha1 ]]
route_rules="$(yq eval-all -rN 'select(.kind == "HTTPRoute") | .metadata.name as $route | .spec.rules[] | [$route, .name] | @tsv' "$access_output")"
while IFS= read -r target; do
  grep -qxF "$target" <<<"$route_rules"
done < <(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .spec.targetRefs[] | [.name, .sectionName] | @tsv' "$access_output")
[[ $(yq eval-all '[select(.kind == "EnvoyExtensionPolicy")] | length' "$access_output") == 2 ]]
# Routing still goes directly to the same Services: no sidecar or proxy backend.
[[ $(yq eval-all -rN 'select(.kind == "HTTPRoute") | .spec.rules[] | select(.name == "api") | .backendRefs[0].name' "$access_output" | sort -u) == access-api ]]

# Omission/removal is open; an explicit /0 is valid and is not a platform allow-list.
yq 'del(.api.http.allowCIDRs, .admin.http.allowCIDRs)' "$access_base" >"$access_values"
render_access
assert_access_count 0
render_access --set-json 'api.http.allowCIDRs=["0.0.0.0/0"]'
assert_access_count 2
[[ $(yq eval-all -rN 'select(.kind == "SecurityPolicy") | .spec.authorization.rules[0].principal.clientCIDRs | join(",")' "$access_output" | sort -u) == '0.0.0.0/0' ]]

# The production field must never override restricted testing/preview listeners.
cp "$access_base" "$access_values"
render_access --set _context.instance.type=testing
assert_access_count 0
render_access --set _context.instance.type=preview --set _context.instance.workload=api --set _context.instance.pullRequest=1
assert_access_count 0
for policy in testing-access preview-access; do
  [[ $(POLICY="$policy" yq eval-all -r 'select(.kind == "SecurityPolicy" and .metadata.name == strenv(POLICY)) | .spec.authorization.defaultAction' argocd/platform/gateway/security-policy.yaml) == Deny ]]
  [[ $(POLICY="$policy" yq eval-all -r 'select(.kind == "SecurityPolicy" and .metadata.name == strenv(POLICY)) | .spec.authorization.rules[0].principal.clientCIDRs | join(",")' argocd/platform/gateway/security-policy.yaml) == '115.145.150.0/24,10.244.0.0/23' ]]
done

# Generated Service names and explicit same-namespace references cannot bypass access.
for reference in '{"name":"api"}' '{"name":"access-api"}' '{"name":"access-api","namespace":"access-production","group":"","kind":"Service","port":80}'; do
  cp "$access_base" "$access_values"
  render_access --set-json "web.http.rules[0].backendRefs=[$reference]"
  assert_access_count 3
done

# Authorization cannot differ within one rule, even for a zero-weight backend.
for reference in '{"name":"web"}' '{"name":"web","weight":0}' '{"name":"unknown"}' '{"name":"access-api","namespace":"another-production"}' '{"name":"api","group":"example.org","kind":"Backend"}' '{"name":"admin"}'; do
  cp "$access_base" "$access_values"
  reject_access 'different allowCIDRs' --set-json "web.http.rules[0].backendRefs=[{\"name\":\"api\"},$reference]"
done
# Identical lists work in either order; the owning web workload's list is not inherited.
yq '.admin.http.allowCIDRs = (.api.http.allowCIDRs | reverse) | .web.http.rules[0].backendRefs += [{"name": "admin"}]' "$access_base" >"$access_values"
render_access
assert_access_count 3

# Mirrors use native Service names (no new alias rewriting), at both filter levels.
mirror='{"type":"RequestMirror","requestMirror":{"backendRef":{"name":"access-api","port":80},"percent":100}}'
for filters in 'web.http.rules[0].filters' 'web.http.rules[0].backendRefs[0].filters'; do
  cp "$access_base" "$access_values"
  render_access --set-json "$filters=[$mirror]"
  assert_access_count 3
  # An unrestricted response backend cannot forward a copy to a restricted workload.
  reject_access 'different allowCIDRs' --set-json "$filters=[$mirror]" --set web.http.rules[0].backendRefs[0].name=web
  reject_access 'different allowCIDRs' --set-json "$filters=[$mirror]" --set "${filters}[0].requestMirror.backendRef.namespace=another-production"
done

# Backend-free redirect rules use their owner, without adding a Service backend.
cp "$access_base" "$access_values"
render_access --set-json 'admin.http.rules=[{"filters":[{"type":"RequestRedirect","requestRedirect":{"scheme":"https"}}]}]'
assert_access_count 3
[[ $(yq eval-all -r 'select(.kind == "HTTPRoute") | .spec.rules[] | select(.name == "access-admin-1") | has("backendRefs")' "$access_output") == false ]]
# Ambiguous sections must not attach a restricted policy to an open sibling rule.
reject_access 'duplicate rule name' --set web.http.rules[1].name=api

# Policies use the same collision-resistant naming helper as other chart resources.
yq '._context.application = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" | .web.http.rules[0].name = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"' "$access_base" >"$access_values"
render_access
assert_access_count 3

# Schema validation covers hidden preview workloads too, rather than trusting the CRD.
cp "$access_base" "$access_values"
for invalid in '[]' 'null' '"115.145.150.0/24"' '[123]' '[null]' '["115.145.150.0/24","115.145.150.0/24"]'; do
  reject_access 'allowCIDRs' --set-json "api.http.allowCIDRs=$invalid"
done
for cidr in '0.0.0.0' '1.2.3.4/33' '256.0.0.0/24' '01.2.3.4/24' '1.2.3/24' '1.2.3.4/-1' '1.2.3.4/01' '1.2.3.4/999' '1.2.3.4/24junk' ' 1.2.3.4/24' '1.2.3.4/24 ' '::/0' '2001:db8::/32' '::ffff:192.0.2.1/128'; do
  reject_access 'allowCIDRs' --set-string "api.http.allowCIDRs[0]=$cidr"
done
reject_access 'allowCIDRs' --set-json 'api.http.allowCIDRs=[]' --set _context.instance.type=preview --set _context.instance.workload=web --set _context.instance.pullRequest=1
# IPv4 prefix boundaries and host bits are valid.
render_access --set-json 'api.http.allowCIDRs=["0.0.0.0/0","255.255.255.255/32","192.0.2.10/24"]'
assert_access_count 3

# Exercise real values-file merge semantics: null cannot silently remove a list.
yq '.api.http.allowCIDRs = null' "$access_base" >"$access_values"
reject_access 'allowCIDRs'
yq '.api.http.allowCIDRs = ["115.145.150.0/24"]' "$access_base" >"$access_values"
printf 'api:\n  http:\n    allowCIDRs: null\n' >"$TEMPORARY_DIRECTORY/access-null-override.yaml"
reject_access 'allowCIDRs' --values "$TEMPORARY_DIRECTORY/access-null-override.yaml"
