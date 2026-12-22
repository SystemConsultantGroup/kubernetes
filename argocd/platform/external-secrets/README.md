# External Secrets Operator

To change a managed workload's environment, edit its
[Vault values](../vault/README.md#managing-application-values), not the generated
Kubernetes Secret. Application metadata does not configure Vault servers,
roles, or paths.

## Supported scope

The operator processes namespaced `SecretStore` and `ExternalSecret` resources.
Cluster stores, cluster generators, ClusterExternalSecrets, and both namespaced
and cluster push secrets are disabled.

The [application chart](../../charts/application/README.md#managed-vault-environment)
creates one `vault` SecretStore per instance and one ExternalSecret per workload
when Vault integration is enabled. If a change does not reach a Deployment,
check the Vault path, then the store and ExternalSecret status before checking
[Reloader](../reloader/README.md). Do not print Secret contents.

## Changes

Helm installs the CRDs. Keep the chart pin synchronized with
`external-secrets.version` in [state.yaml](../../../state.yaml).
Treat enabling another controller or cluster-scoped CRD as an authorization
change. Validate CRD upgrades and conversion compatibility before changing the
major chart version; deleting an ExternalSecret can also remove the Kubernetes
Secret it owns.
