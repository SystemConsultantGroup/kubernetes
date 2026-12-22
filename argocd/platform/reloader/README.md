# Reloader

Creating, changing, or deleting a referenced Secret or ConfigMap can roll a
managed Deployment. For an unexpected restart, check Reloader events and the
Pod template's `reloader.stakater.com/last-reloaded-from` annotation before
changing replicas or images. The managed ApplicationSets tell Argo CD to ignore
that annotation so self-healing does not undo the rollout.

Reloader watches namespaces labeled `platform.scg.sh/application` and ignores
Jobs and CronJobs. The application chart sets `reloader.stakater.com/auto` on
every Deployment. With managed Vault integration enabled, it also names the
generated Secret in `secret.reloader.stakater.com/reload`.

Keep the chart pin synchronized with `reloader.chart` in
[state.yaml](../../../state.yaml). Changes to the namespace selector or reload
strategy can affect every managed application.
