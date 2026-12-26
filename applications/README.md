# Applications

Open a pull request for changes under `applications/<application>/`. You don't
need cluster credentials or `k`. **Merging to `main` deploys the change**:
Argo CD also removes resources deleted from Git. Never commit credentials.

| Task | Where to start |
| --- | --- |
| Add an application | Choose [managed](#managed-application) or [custom Kustomize](#custom-kustomize-application), never both. |
| Change a managed workload | Edit `meta.yaml` for runtime settings shared by all instances. For [secret values](#managed-secret-values), use Vault instead. |
| Release a managed image | Use the [delivery workflow](../.github/workflows/README.md) in the source repository, or update the target instance's source and image together here. |
| Investigate a deployment | Check the [application logs](#application-logs). |

## Managed application

Start here unless you need resources the
[shared chart](../argocd/charts/application/README.md#workload-fields) doesn't support.

1. Choose lowercase DNS-style application and workload names (prefer concise
   role names such as `be` and `fe`, without environment suffixes like `-prod`).
   Match new source repositories and GHCR image names to
   `<application>-<workload>` (or `<application>` for single-workload apps).
   Leave room for instance suffixes: each
   [generated name](../argocd/charts/application/README.md#naming-model)
   for an Application and namespace must fit 63 characters.
1. Define each workload in `meta.yaml`. Put `source` and `image` only in the
   instance files (locks).
1. Create `instances/production.yaml` and, if needed, `instances/testing.yaml`.
   Each must contain exactly the workload keys from `meta.yaml`, even when you
   add or rename a workload later.
1. Submit the files together for [review](#validation-and-detailed-schema).
   Once merged, you can [automate lock updates](../.github/workflows/README.md)
   and [previews](#preview-instances) from the source repository.

### Minimal example

For a public HTTP service, adapt this simplified version of
[`example/meta.yaml`](example/meta.yaml). Use your own hostname and port:

```yaml
fe:
  http:
    port: 8080
    domain: example.scg.sh
```

Pair it with `instances/production.yaml`. Replace the example repository,
full lowercase 40-character Git SHA and SHA-256 image digest with values from
**one build**. Never use a mutable tag. See the
[actual lock](example/instances/production.yaml) and
[lock format](../argocd/charts/application/README.md#immutable-locks).

```yaml
fe:
  source:
    repository: https://github.com/example/frontend.git
    revision: 0123456789abcdef0123456789abcdef01234567
  image: registry.example.org/example/frontend@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
```

In `example-production`, Service `example-fe` forwards port 80 to container
port 8080. `domain` adds a public HTTPS route and selects the
[certificate issuer](../argocd/charts/application/README.md#production-domains)
automatically. Confirm DNS ownership before adding a hostname.
[ExternalDNS](../argocd/platform/external-dns-scg.sh/values.yaml) publishes
only `scg.sh` records. For `scg.skku.ac.kr`, ask the platform team to authorize
the exact hostname before merge and coordinate the address change separately.

The [example application](example/README.md) also demonstrates a
readiness probe and [HTML injection](../argocd/charts/application/README.md#httpinject).
Injected content is public; review the response and CSP restrictions before use.

### Production client CIDRs

Managed production routes are public by default. To restrict one, set
[`http.allowCIDRs`](../argocd/charts/application/README.md#httpallowcidrs)
on the **destination workload**, as in [Exhibition](exhibition/meta.yaml).
Removing it reopens access; `0.0.0.0/0` permits all IPv4 clients. Split rules
if destinations or mirrors need different lists.

This controls managed Gateway ingress only, not direct Service calls,
application proxies or other applications' routes. Ask platform reviewers to
verify which client IP the Gateway sees behind a proxy before relying on it.

### CPU and memory

Before changing `resources` or `replicas`, check the
[defaults and quotas](../argocd/charts/application/README.md#defaults-and-quotas)
for every instance. Leave room for rolling updates. If you request more than
`1Gi` memory, explicitly raise the limit to cover the request in testing and
preview. Explain additional capacity needs in your pull request.

### Route to another workload

To serve a web UI and API on one domain, follow the
[two-workload example](../argocd/charts/application/README.md#httprules).
Add `web` and `api` to `meta.yaml` and lock both in production and, if enabled,
testing. Even without its own domain, `api` **is public** through `web` at
`/api`. Set `api.http.allowCIDRs` to restrict that destination.

### Preview instances

The delivery workflow creates or updates a preview for a same-repository pull
request and removes its lock on close. For a manual preview, put just `source`
and `image` at the top level of `instances/preview/<workload>/<pull-request>.yaml`.
Use the positive PR number without leading zeros. For example,
`example/instances/preview/fe/123.yaml` creates `example-preview-fe-123`.
Unlike a production lock, the file has no `fe:` wrapper:

```yaml
source:
  repository: https://github.com/example/frontend.git
  revision: fedcba9876543210fedcba9876543210fedcba98
image: registry.example.org/example/frontend@sha256:fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210
```

Only the selected workload runs, with one replica. If a route references other
local workloads, set up testing first: the route uses their testing Services.
For the [HTTP example](#minimal-example), the testing and preview hosts are
`example.testing.scg.sh` and `example-fe-123.preview.scg.sh`. Internet access
is limited to `115.145.150.0/24` regardless of `allowCIDRs`.

### Managed secret values

Have an authorized team member set runtime secrets in
[Vault](../argocd/platform/vault/README.md#managing-application-values), not
in `meta.yaml`. Managed workloads receive them as environment variables.
Validate required values at startup: a missing Vault path is allowed.

Production and testing have separate paths. **Preview code inherits testing
values**, then applies overrides shared by all previews of that workload.
Use only sandbox credentials safe for unreviewed code.

## Application logs

Open **Application Logs** in [Grafana](https://grafana.platform.scg.sh) and
filter by application and instance type, then workload, Pod or container.
All Pods in labeled managed and custom namespaces contribute stdout and stderr;
no extra Pod labels are needed. Unmarked namespaces are excluded.

Anyone with Grafana metrics access can see these logs. **Never log credentials,
tokens, session values or personal data.** Keep request IDs in the log body,
not labels. Logs are retained for seven days on unreplicated node-local
storage. Don't rely on them as an audit archive.

## Custom Kustomize application

Define all resources in `applications/<application>/kustomization.yaml`
(not `kustomize.yaml`), as in the [Discord bot](individual-obinox-discord-bot/README.md).
Do not add `meta.yaml` or `instances/`. There are no managed testing or preview
instances.

The Application and namespace both use the application directory name. Explicit
namespaces may target **only that namespace**. Let Argo CD create it whenever
possible. If you must declare a Namespace, preserve the platform labels,
including these for log collection:

```yaml
metadata:
  name: <application>
  labels:
    platform.scg.sh/application: <application>
    platform.scg.sh/instance-type: custom
```

## Validation and detailed schema

Before requesting review, check that the diff contains only the intended
workloads, locks, routes and Services. Call out public access changes, removals
and any data migration or cutover. Keep local configuration and credentials out
of the PR. The managed chart rejects unknown fields; use the
[field reference](../argocd/charts/application/README.md) for supported options.

**Platform reviewers:** Git review is the authorization boundary. Run repository
checks and review affected local renders, including generated names, namespaces,
secret references and routing. See [ApplicationSets](../argocd/application-sets/README.md)
for how files become deployments.
