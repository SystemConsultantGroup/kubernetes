# argocd

Forwards the Argo CD server to `http://localhost:8080`.

## Usage

```bash
k forward argocd
```

Open `http://localhost:8080` in your browser. Leave the command running in
the foreground and press Ctrl+C to stop it.

## Behavior

Argo CD serves HTTP behind service port 443. The command runs:

```bash
kubectl port-forward service/argocd-server -n argocd 8080:443
```

## Prerequisites

- Local port 8080 is available.
- The repository `kubeconfig` allows port forwarding in `argocd`.
- Argo CD is installed and its `argocd-server` service is healthy.

The command accepts no arguments.
