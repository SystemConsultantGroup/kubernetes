# Managed application chart

Use the [application guide](../../../applications/README.md) to create or update
an application. This reference explains what to put in each file and what the
chart creates. Custom Kustomize applications don't use this chart.

| Change | Where to edit |
| --- | --- |
| How a workload runs in **all** instances | [Workload fields](#workload-fields) in `meta.yaml` |
| Which build runs in **one** instance | [Immutable locks](#immutable-locks) under `instances/` |
| Environment secrets | [Vault values](#managed-vault-environment), not Git |
| Service exposure or routing | [`http`](#http) in `meta.yaml` |
| Shared behavior for all managed applications | [Platform templates and schema](#platform-reference) |

## Workload fields

Each top-level key in `meta.yaml` names a workload. Use 1–63 lowercase letters,
digits, or hyphens, starting and ending with a letter or digit. A minimal web
workload with an internal Service and a readiness check looks like this:

```yaml
web:
  http:
    port: 8080
  readinessProbe:
    httpGet:
      path: /ready
      port: http
```

| Field | Behavior |
| --- | --- |
| `replicas` | Positive integer, default `1`. Previews always run one replica. |
| `runAsUser`, `runAsGroup` | Optional container UID and primary GID overrides. Set either or both to integers from `1` to `4294967294`. |
| [`deploymentStrategy`](#deploymentstrategy) | `RollingUpdate` (default) or `Recreate` |
| [`resources`](#resources) | Kubernetes container requests and limits, subject to namespace defaults and quotas |
| [`env`](#env) | Explicit environment variables, including individual key references |
| [`envFrom`](#envfrom) | Import a Secret or ConfigMap as environment variables |
| [`readinessProbe`](#readinessprobe) | Kubernetes readiness check |
| [`http`](#http) | Container port, Service, and optional Gateway routing and policies |

The chart runs one non-root container per Pod with privilege escalation disabled,
all capabilities dropped, and no automatic service account token mount. Leave
`runAsUser` and `runAsGroup` unset to keep the image defaults. For an existing
image that needs overrides, verify that it starts and can write to its required
paths under the chosen IDs. The overrides do not grant filesystem permissions.

The chart does not expose custom commands, extra ports, volumes, service
accounts, or liveness and startup probes. For other Pod settings, consider a
custom application.

## Platform certificate pre-issuance

Platform operators can list an exact, not-yet-managed application name in
`_context.productionCertificatesOnly` in the chart’s `values.yaml`. Before
adding its normal production lock and metadata, confirm Argo CD reconciled the
chart change. Render with the production AppSet context and verify that only
the expected Certificates render. The normal lock is still required; testing
and previews are unchanged.

Never select a live managed production application: Argo CD would prune its
workloads, routes, and other managed resources. Removing the selection starts
the normal deployment. Coordinate that change as a cutover and keep the same
Certificate and Secret names. To abandon staging without deploying, remove
the production lock before removing the selection; never revert the guard
alone while the lock is present.

## Immutable locks

Each rendered workload needs exactly `source` and `image` from the same build.
Key [production and testing locks](../../../applications/README.md#minimal-example)
by workload name. In a [preview lock](../../../applications/README.md#preview-instances)
such as `instances/preview/web/42.yaml`, omit the `web:` wrapper. The path
identifies the workload and pull request.

- `repository`: HTTPS URL ending in `.git`, without credentials, query, or fragment.
- `revision`: full 40-character lowercase hexadecimal commit ID.
- `image`: lowercase registry host (DNS name or `localhost`), optional numeric
  port, repository path, and `@sha256:` followed by 64 lowercase hex digits.
  Tags are not accepted.

## `deploymentStrategy`

The default strategy is `RollingUpdate` with `maxUnavailable: 0` and
`maxSurge: 1`, so Kubernetes starts a replacement Pod and waits for its
`readinessProbe` before terminating the old Pod. HTTP workloads using
`RollingUpdate` also receive a 5-second `preStop` sleep so Envoy Gateway can
drain endpoints before `SIGTERM` arrives.

Use `deploymentStrategy: Recreate` if the old Pods must stop before their
replacements start. This causes downtime. It doesn't enforce a single replica
or replace database migration locking.

### Rollout history

After a successful rollout, each Deployment keeps up to three inactive
ReplicaSets in production, one in testing, and none in previews. **Roll back in
Git** by reverting the relevant lock or configuration change. Argo CD would
undo a manual change in the cluster.

## `resources`

```yaml
resources:
  requests:
    cpu: 100m
    memory: 128Mi
  limits:
    memory: 512Mi
```

Use Kubernetes quantities. The chart passes `requests`, `limits`, and resource
`claims` to the container; Kubernetes validates the individual resources.

### Defaults and quotas

On Pod admission, a `LimitRange` supplies default requests of `100m` CPU and
`128Mi` memory when neither request nor limit is set for that resource. If only
a limit is set, Kubernetes normally copies it into the request. There is no
default CPU limit. Testing and preview default to a **`1Gi` memory limit**;
if you request more, explicitly set a limit at least as high as the request.

| Namespace | Priority | Total CPU requests | Total memory requests | Total memory limits |
| --- | --- | ---: | ---: | ---: |
| Production | Default (0) | No quota | No quota | No quota or default limit |
| Testing | `scg-testing` | 4 | `8Gi` | `16Gi` |
| Each preview | `scg-preview` | 2 | `4Gi` | `8Gi` |

Allow space for old and new Pods during rolling updates. Kubernetes rejects
Pods over budget rather than resizing them. If a rollout stalls, operators
should check Deployment and ReplicaSet events for `FailedCreate` and confirm the
[priority classes](../../README.md#scheduling-priority) exist. New defaults
don't resize running Pods.

## `env`

Quote literal values that YAML could interpret as numbers or booleans.
Use a non-optional `secretKeyRef` to block startup until a required key exists:

```yaml
env:
  - name: PORT
    value: "8080"
  - name: API_TOKEN
    valueFrom:
      secretKeyRef:
        name: shop-web-environment
        key: API_TOKEN
```

Each entry needs a `name`. Use `value` or one `valueFrom` source:
`secretKeyRef`, `configMapKeyRef`, `fieldRef` (for example, `metadata.name`),
or `resourceFieldRef`. The Kubernetes schema also includes `fileKeyRef`, but
managed metadata cannot mount the required volume.

## `envFrom`

```yaml
envFrom:
  - configMapRef:
      name: shop-config
  - secretRef:
      name: shop-secrets
    prefix: SHOP_
```

The referenced objects must exist in the namespace unless marked optional.
The chart imports the managed Vault Secret first, then your `envFrom` entries
in order. Later sources override earlier ones. Explicit `env` wins over all of
them.

## Managed Vault environment

The platform enables Vault centrally. Use environment variable names such as
`DATABASE_URL` at the [Vault path for the instance](../../platform/vault/README.md#managing-application-values).
Production and testing read their own paths. Previews import testing first,
then apply the preview override.

> [!WARNING]
> Preview code can read testing credentials. Use sandboxed values safe for
> unreviewed code. All previews of a workload share the same override path.

Each namespace gets a SecretStore using the shared `applications` role. Each
workload gets an ExternalSecret and an **optional** `envFrom` reference to
`<application>-<workload>-environment`. Missing data need not prevent startup;
validate required settings in the application or use [explicit keys](#env).

External Secrets polls every 15 seconds and owns the generated Secret. Vault
changes can create, update, or remove it and trigger a rollout through Reloader.

## `readinessProbe`

Pick one handler. HTTP and TCP probes accept a port number or the named port
`http` created by [`http.port`](#http). gRPC requires a numeric port.

| Handler | Example |
| --- | --- |
| HTTP | `httpGet: {path: /ready, port: http}` |
| TCP | `tcpSocket: {port: 8080}` |
| Exec | `exec: {command: [test, -f, /tmp/ready]}` |
| gRPC | `grpc: {port: 9090, service: health}` |

Set `initialDelaySeconds`, `periodSeconds`, `timeoutSeconds`, `successThreshold`,
and `failureThreshold` alongside the handler as needed. Kubernetes applies its
usual defaults and validation.

## `http`

| Desired exposure | Configuration |
| --- | --- |
| No Service or declared container port | Omit `http` |
| ClusterIP Service only | Set `http.port` to the listening port (`1`–`65535`) |
| Reachable through the Gateway | Also set [`http.domain`](#httpdomain), or route from another workload's [rules](#httprules) |
| Restrict production clients | Set [`http.allowCIDRs`](#httpallowcidrs) on the destination workload |
| Insert public HTML into Gateway responses | Set [`http.inject`](#httpinject) |

The Service listens on TCP port **80** and forwards to the container port named
`http`. Bind the application to an address reachable via the Pod IP, not just
loopback. A ClusterIP Service alone doesn't isolate callers within the cluster.

## `http.domain`

Use a hostname, a `{name, external}` object, or a non-empty list of unique
entries. Hostnames must be lowercase DNS names without a wildcard or trailing
dot (up to 253 characters, 63 per label).

```yaml
http:
  port: 8080
  domain:
    - shop.scg.sh
    - name: legacy.example.org
      external: true
```

### Production domains

Each domain gets a ListenerSet and HTTPRoute on the public Gateway.

| Domain | Listener | DNS and TLS |
| --- | --- | --- |
| String or `external: false` | HTTPS, port 443 | cert-manager Certificate and TLS Secret; ExternalDNS can publish supported zones |
| `external: true` | HTTP, port 80 | Excluded from ExternalDNS; arrange DNS and TLS termination outside the platform |

Leave `http.certificateIssuer` unset for automatic selection per hostname,
even when one workload serves multiple zones. `scg.skku.ac.kr`,
`icc.skku.ac.kr`, their subdomains, and the exact names `cssys.cs.skku.ac.kr`,
`eeegrd.skku.edu`, and `s-top.cs.skku.edu` use `zerossl-bindizr`. Other names default to
`zerossl-cloudflare`. A value explicitly set on the workload overrides these
defaults for all its non-external production domains.

Before merging a new Bindizr hostname, have a platform operator
[authorize its challenge](../../platform/cert-manager/README.md#authorize-a-hostname).
Selecting an issuer neither grants DNS access nor creates address records.

### Testing and preview domains

These instances use wildcard DNS and HTTPS listeners, not per-instance
certificates. `external` and `certificateIssuer` have no effect. The platform
[restricts these listeners](../../platform/gateway/README.md#client-network-boundary);
application settings cannot widen access.

Set `http.productionOnly: true` to contribute a domain owner's rules only in
production. This optional boolean defaults to `false` and requires `http.domain`.
The chart skips those rules before selecting testing or preview routes, so they
get no HTML injection policies there. Another owner's matching rules can still
route to the workload's Service. This setting doesn't disable the workload,
withhold production routes, or gate startup.

- Testing combines the remaining domain owners' rules on
  `<application>.testing.scg.sh`. Check for conflicting paths.
- A preview uses `<application>-<workload>-<pull-request>.preview.scg.sh`.
  It includes each remaining domain owner's full rule set if a rule targets the
  preview workload. Other local workload references in those rules use testing
  Services. When needed, the chart adds a ReferenceGrant in
  `<application>-testing` for HTTPRoutes from that preview namespace to reference
  Services there.

## `http.rules`

Omit `rules` to forward all paths to the domain owner's Service. To customize
routing, set `domain` and a non-empty list of Gateway API `HTTPRouteRule`
objects. This example sends `/api` to the `api` workload and everything else to
`web`:

```yaml
web:
  http:
    port: 8080
    domain: shop.scg.sh
    rules:
      - name: api
        matches:
          - path:
              type: PathPrefix
              value: /api
        backendRefs:
          - name: api
      - name: frontend
api:
  http:
    port: 9000
```

To give `api` its own production hostname, set `api.http.domain` to
`api.shop.scg.sh` and `api.http.productionOnly` to `true`. This keeps the API
host's default `/` rule from competing with `web`'s fallback in testing. In
testing and API previews, `web`'s `/api` rule still routes to the API Service.

### Backend references

Use a workload key such as `api` in `backendRefs`. The chart expands it to the
local Service name (for example, `shop-api`) and defaults its port to `80`.
Explicit namespaces, non-empty groups, and non-Service kinds bypass expansion.
Use native Service names in request mirrors.

Omitting `backendRefs` selects the owner's Service unless the rule contains a
`RequestRedirect`. Redirect-only rules get no default backend.

### Matches, filters, and timeouts

| Rule field | Guidance |
| --- | --- |
| `name` | Use distinct names within a route. Default: `<application>-<workload>-<rule-number>`, starting at 1. |
| `matches` | Up to 64 alternatives by path, headers, query parameters, or method. Default: `PathPrefix` `/`. Use absolute paths for `Exact` and `PathPrefix`. |
| `backendRefs` | Up to 16 destinations with optional weights and backend filters. Default weight: `1`. |
| `filters` | Header changes, mirroring, redirects, URL rewrites, CORS, or extension references. Don't combine `RequestRedirect` and `URLRewrite`. |
| `timeouts` | For example, `{request: 30s, backendRequest: 25s}`. Backend timeout must not exceed a nonzero request timeout. |

See the [generated schema](values.schema.json) for the pinned Gateway API
fields and limits. Controller support and semantic validation still apply.

## `http.allowCIDRs`

Restrict managed production ingress **on the destination workload**, even if
another workload owns the domain. The list applies across all its managed
production routes, including `external: true` domains.

```yaml
http:
  port: 8080
  domain: admin.scg.sh
  allowCIDRs:
    - 115.145.150.0/24
    - 203.0.113.10/32
```

Use unique IPv4 networks with explicit `/0`–`/32` prefixes. Use `/32` for one
address. Host bits select the containing network. Bare addresses, IPv6, leading
zeros, `null`, and empty lists are invalid. **Removing the field reopens access**;
`0.0.0.0/0` also allows all IPv4 clients. Testing and preview validate syntax
but use only the platform listener restrictions.

### Routing semantics

Envoy authorizes a rule before choosing a backend. All destinations must have
**identical CIDR strings** (order doesn't matter). Split the rule if lists
differ or it mixes open and restricted destinations. Equivalent network
spellings aren't normalized. This check includes:

- zero-weight backends and disabled mirrors, including backend-level mirrors;
- generated Service names in this namespace, even with an explicit namespace;
- the domain owner when there are no backends, including redirects;
- unknown, non-Service, or out-of-instance targets, treated as unrestricted.

Each restricted rule needs a unique name. Its Envoy `SecurityPolicy` denies by
default, with no Pod CIDR exception. This does **not** restrict direct Service
calls, application proxies, custom routes, or routes owned by other applications.
Platform review of merged Git changes remains the authorization boundary.

Argo CD submits policies in wave `-1`, but reconciliation isn't atomic. Operators
should check policy acceptance and test both allowed and denied clients after
an authorized rollout. Verify [client IP handling](../../platform/gateway/README.md#client-network-boundary)
before relying on upstream proxies.

## `http.inject`

```yaml
http:
  port: 8080
  domain: shop.scg.sh
  inject: |
    <script src="/notice.js" defer></script>
```

Use 1–65,536 characters of **public** HTML, never secrets. Port `15000` isn't
allowed with injection. The Gateway applies an `EnvoyExtensionPolicy` to the
whole rule, not to direct Service calls. For explicit backends, use local
workload keys; conflicting injection strings in a rule fail rendering.

The pinned Wasm filter inserts the snippet before the closing `body` tag
(case-insensitive) or appends it if none exists. It only changes successful
`text/html` responses, skipping `HEAD`, attachments, compressed responses, and
responses declaring trailers. It removes invalidated length and validator
headers but doesn't alter Content Security Policy. Allow the script or style
in the application first.

## Platform reference

### Values assembly

[ApplicationSets](../../application-sets/README.md) supply `_context.application`,
`_context.instance.type`, and the trusted Vault settings. Only previews also
supply `instance.workload` and a positive integer `instance.pullRequest`.
[Chart defaults](values.yaml) pin the injector URL and SHA-256. Never define
`_context` in application files.

Helm validates the merged values. Repository checks separately enforce the
boundary between metadata and locks. A production or testing instance renders
all workloads; a preview renders only its selected workload.

### Naming model

The [generated identity](../../application-sets/README.md#generated-identities)
is the release and namespace. Within it, Deployments and Services use
`<application>-<workload>`. Production ListenerSets and HTTPRoutes append the
first eight hex digits of the hostname's SHA-256; their Certificates and TLS
Secrets add `-tls`. Long chart-controlled names retain a readable prefix and
stable hash. This doesn't shorten ApplicationSet identities.

### Local rendering

Chart changes can affect every managed workload. From the repository root in
`nix develop`, render with the actual namespace so Service references resolve
correctly. Include the Vault settings to inspect generated secret references:

```bash
helm template example-production argocd/charts/application \
  --namespace example-production \
  --values applications/example/meta.yaml \
  --values applications/example/instances/production.yaml \
  --set _context.application=example \
  --set _context.instance.type=production \
  --set _context.secrets.enabled=true \
  --set-string _context.secrets.server=https://vault.platform.scg.sh
```

Inspect images, Pod templates, Services, routes, policies, and certificates.
Run repository checks for testing and preview coverage. Don't apply rendered
output to a cluster for validation.

### Generated schema

Edit [the schema source](values.schema.source.json) or the upstream version
pins in [cluster state](../../../state.yaml), never `values.schema.json` directly.
Regeneration downloads the pinned Kubernetes and Gateway API definitions:

```bash
k render application-schemas
k render application-schemas --check
```
