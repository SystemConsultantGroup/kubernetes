# Example HTTP service

Use this [Node.js service](https://github.com/SystemConsultantGroup/kubernetes-example)
as a [managed application](../README.md#managed-application) example:

- [Metadata](meta.yaml) exposes `fe` at `example.scg.sh`, checks `/readyz` on
  port 8080 and demonstrates [Gateway HTML injection](../../argocd/charts/application/README.md#httpinject).
  Omit `http.inject` if you don't want the demo script.
- Compare the [production](instances/production.yaml) and
  [testing](instances/testing.yaml) locks with the
  [preview format](../README.md#preview-instances). Each pins its own build.

## Vault example

**Use only public demonstration values for these five variables.** The service
returns them in its response. Expected results with the example values:

| Variable | Production | Testing | Preview result |
| --- | --- | --- | --- |
| `EXAMPLE_MESSAGE` | `Hello from production` | `Hello from testing` | `Hello from preview` |
| `ENVIRONMENT` | `production` | `testing` | `preview` |
| `INHERITED_VALUE` | `production-independent` | `inherited-from-testing` | `inherited-from-testing` |
| `OVERRIDDEN_VALUE` | `production` | `testing-base` | `preview-override` |
| `PREVIEW_ONLY_VALUE` | unset | unset | `only-from-preview` |

[Previews](../README.md#managed-secret-values) inherit `INHERITED_VALUE` from
testing, override three values and add `PREVIEW_ONLY_VALUE`. The override is
shared across PRs.
