# initialize

Sets up Grafana Secrets or initializes Vault on a live cluster.

## Subcommands

- `monitoring` creates or updates Grafana's Dex client and administrator
  Secrets on an existing cluster. `k install argocd` also sets these up.
- `vault` initializes fresh storage or updates policies and roles while a
  valid bootstrap root token remains. Run it after Argo CD deploys Vault.

## Usage

```bash
k initialize <command>
```

Running `k initialize` lists subcommands. Both subcommands change live state
without prompting. Review `k initialize <command> --help` before proceeding.
