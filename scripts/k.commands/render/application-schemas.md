# application-schemas

Renders or checks the managed application chart schema.

## Behavior

The command downloads the pinned Kubernetes OpenAPI document and Gateway API
`HTTPRoute` CRD, selects the types used by application metadata, and merges
those definitions with the chart's source schema.
It removes descriptions, makes structured objects strict, normalizes Kubernetes
`IntOrString`, and writes:

```text
argocd/charts/application/values.schema.json
```

`--check` compares the result with the file in your working tree. It exits
with an error if the file is missing or stale, without writing to the chart.

## Usage

```bash
k render application-schemas
k render application-schemas --check
```

## Prerequisites

- `state.yaml` contains `kubernetes.version` and `gateway-api.version`.
- `curl`, `jq`, and `yq` are available.
- Network access to the pinned definitions on `raw.githubusercontent.com` is
  available.

Edit `argocd/charts/application/values.schema.source.json` or the relevant
version pin, never the generated schema. Rerun without `--check` and review
the diff.
