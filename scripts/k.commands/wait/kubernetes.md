# kubernetes

Waits up to 10 minutes for every active pod in every namespace to become Ready.

## Behavior

The command polls all namespaces every five seconds. It ignores `Succeeded`
pods and stops immediately on a `Failed` pod. Every other pod must report
`Ready=True`. An empty pod list also passes.

An optional component name changes only the progress messages; it does not
limit the check to that component.

## Usage

```bash
k wait kubernetes [component]
```

## Prerequisites

- The repository `kubeconfig` can list pods across all namespaces.

The default component label is `Kubernetes`. On failure or timeout, inspect
the reported `namespace/pod` names, even if unrelated to that component.
