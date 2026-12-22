# render

Renders state-derived schemas and Kubernetes manifests.

## Usage

```text
k render [command]
```

With no subcommand, `k render` updates the tracked application schema and
then replaces the ignored `.rendered/` manifest tree. To check the schema
without changing either output, use `k render application-schemas --check`.

## Subcommands

- `application-schemas` renders or checks the committed managed-application
  schema.
- `manifests` renders bootstrap, GitOps root, platform, and application
  manifests for inspection.

Rendering does not contact or change the live cluster. It downloads artifacts
at the versions pinned in `state.yaml`, so network access is required.
