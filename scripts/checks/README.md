# Repository checks

These checks validate repository contracts without accessing a live cluster.
Run the complete pinned suite from the repository root:

```bash
nix flake check
```

| Area | What is checked |
| --- | --- |
| Formatting | Markdown, Nix, shell, and YAML formatting |
| Shell | Bash syntax for `scripts/k`; ShellCheck for the dispatcher, completions, commands, and checks |
| Documentation | Local Markdown links, excluding intentionally untracked sensitive appendices |
| State | Platform pins match `state.yaml`; node patches use the expected nameservers |
| Applications | One layout, exact lock fields, workload consistency, preview paths, identity limits, and namespace boundaries |
| Rendering | Root, platform, and custom Kustomizations, every managed instance, long-name collisions, production CIDR policies, and the HTML injector checksum |
| Observability | Prometheus, Grafana, Loki, and Alloy versions, local renders, storage, exposure, dashboards, and application-only log collection |
| Worker | Vault KMS compatibility tests |

CIDR regressions cover open defaults, production-only rule targets, local Service
references, mirrors, incompatible backend lists, redirects, strict IPv4 CIDR
validation, and coexistence with HTML injection. These checks render locally;
they do not test live proxy traffic.

Keep checks deterministic, credential-free, and safe without kubeconfig or
talosconfig. Network-dependent schema generation and Wrangler checks remain
explicit validation steps documented in [`../../AGENTS.md`](../../AGENTS.md).
