# Argo CD

Argo CD reconciles `main` with pruning and self-healing. Use Git for ordinary
changes and upgrades. The [Argo CD UI](https://argocd.platform.scg.sh) uses
GitHub sign-in and defaults to read-only access.

| Task | Start here |
| --- | --- |
| Deploy or update an application | [Application guide](../applications/README.md) |
| Check why an application appeared, disappeared, or changed namespace | [ApplicationSets](application-sets/README.md) |
| Change how managed workloads render | [Shared chart](charts/README.md) |
| Troubleshoot a cluster service | [Platform components and sync order](platform/README.md) |
| Review permitted repositories, destinations, or resource kinds | [AppProjects](projects/README.md) |

The [root Application](root-application.yaml) reconciles [this Kustomization](kustomization.yaml).
Before merging a platform change, check affected namespaces, permissions, sync
waves, credentials, and cluster-scoped resources.

## Bootstrap

Use [`k install argocd`](../scripts/k.commands/install/argocd.md) only during
initial setup or recovery **before GitOps is available**. Kubernetes and Cilium
must already work. The command changes the live cluster without prompting.

It installs the pinned chart, creates Secrets from encrypted bootstrap values,
applies the root Application, and removes the initial admin Secret. The root
then manages Argo CD itself, Cilium, Gateway API, and other platform services.
Bootstrap and ongoing reconciliation share [the same values](values.yaml).
Keep OAuth and webhook secrets out of that file.

## Access and refresh

Configure **both** GitHub repository webhooks for push events with
`application/json` and the same `ARGOCD_GITHUB_WEBHOOK_SECRET` from encrypted
bootstrap data:

| URL | What it refreshes |
| --- | --- |
| `https://argocd.platform.scg.sh/api/webhook` | Existing Applications via the Argo CD API server |
| `https://argocd.platform.scg.sh/applicationset-webhook` | File discovery via the ApplicationSet controller |

The Gateway rewrites the second path to the controller's `/api/webhook`.
If deliveries fail, Argo CD polls Git every 120 seconds plus up to 60 seconds
of jitter. Managed ApplicationSet generators poll every 180 seconds.

## Scheduling priority

The root installs [non-preempting PriorityClasses](priority-classes.yaml) in
wave 0, before the ApplicationSets. They order pending Pods without reserving
cores or evicting running Pods. A non-preempting Pod can still be preempted by
another class. None of these classes is the global default.

| Priority | Intended use |
| ---: | --- |
| 100000 | `scg-critical` for critical data and identity services |
| 50000 | `scg-infrastructure` for shared platform services |
| 0 | Production and other unclassified workloads (Kubernetes default) |
| -1000 | `scg-testing` for managed testing instances |
| -2000 | `scg-preview` for managed previews |

The two higher classes are opt-in and reserved for platform use. Check custom
applications for explicit priority settings. Assigning a class changes the Pod
template and can trigger a rollout. Plan a supervised change before assigning
one to PXC, Vault, or another stateful workload.
