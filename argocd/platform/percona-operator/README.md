# Percona PXC Operator

To add or change a Percona XtraDB Cluster (PXC), use the separate
[MySQL Application](../mysql/README.md). Installing the operator alone does not
create a database. It watches only the `mysql` namespace, generates each
cluster's system-user Secret, and leaves backup credentials to namespaced
External Secrets. Keep credentials out of this directory and use only reviewed,
approved credential workflows.

Argo CD starts [local storage](../local-path-provisioner/README.md) in wave 1,
the operator in wave 2, and MySQL in wave 3. Waves do not guarantee readiness.
Verify the operator and the provisioner's `/var/mnt/data` path before creating
database claims.

The Helm chart and operator are pinned to 1.20.0. Render and inspect the chart
before upgrading the operator separately from PXC database versions.

**Do not remove the operator or its CRDs while any PXC custom resource exists.**
The operator Application has `Prune=false` to protect against accidental Git
deletion.
