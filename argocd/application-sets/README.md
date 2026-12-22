# ApplicationSets

If an Application is missing, first check its path on `main`. Each directory
under `applications/` must use exactly one [application layout](../../applications/README.md).
If a path changed recently, check the [discovery webhook](../README.md#access-and-refresh).

## Generated identities

Paths below are relative to `applications/<app>/`. Each Argo CD Application
lives in `argocd`. Its name is also the destination namespace and, for managed
instances, the Helm release name.

| Trigger file | Generated name | Generator |
| --- | --- | --- |
| `instances/production.yaml` | `<app>-production` | [Static](instances.yaml) |
| `instances/testing.yaml` | `<app>-testing` | [Static](instances.yaml) |
| `instances/preview/<workload>/<pr>.yaml` | `<app>-preview-<workload>-<pr>` | [Dynamic](instances.yaml) |
| `kustomization.yaml` | `<app>` | [Custom](kustomize.yaml) |

> [!CAUTION]
> A rename can delete the old Application and its resources before replacements
> are ready. Treat identity changes as migrations. Check for name collisions,
> review pruning and storage retention, and keep generated names within 63
> characters.

## What each generator owns

- **Static** passes `meta.yaml` and the production or testing lock to the
  [shared chart](../charts/application/README.md) as separate values files.
- **Dynamic** reads `source` and `image` from the preview file and derives the
  workload and positive pull request number from its path.
- **Custom** renders the directory directly with Kustomize, without managed
  chart defaults or automatic secret integration.

Both managed generators supply the [Vault settings](../platform/vault/README.md).
Application metadata cannot override the server, enablement, or paths. Argo CD
ignores Reloader's Pod-template annotation so it won't undo a Secret-triggered
rollout.

## Changing discovery

All generators use the [applications project](../projects/README.md), automated
sync, pruning, self-healing, and namespace creation. Namespace labels enforce
restricted Pod security and allow attachment to the public Gateway.

Review changes to generators, source repositories, `main` tracking, projects,
namespace labels, or sync policy across **all** matching applications. Keep
the sets in the [root Kustomization](../kustomization.yaml).
