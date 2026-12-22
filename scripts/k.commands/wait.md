# wait

Waits for Talos or Kubernetes health checks to succeed.

## Subcommands

- `kubernetes` waits up to 10 minutes for active pods in every namespace to
  become Ready. It skips succeeded pods and stops on any failed pod.
- `talos` checks direct API access to each declared node, then runs one
  cluster health check with the full control-plane node list.

## Usage

```text
k wait kubernetes [component]
k wait talos
```

Running `k wait` lists subcommands. The optional `component` changes progress
messages only; it does not filter pods.

## Prerequisites

- `kubernetes` needs a reachable repository kubeconfig.
- `talos` needs a repository talosconfig and reachable declared nodes.

Both commands return a non-zero status if their checks fail or time out.
