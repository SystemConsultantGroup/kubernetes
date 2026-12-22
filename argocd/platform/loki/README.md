# Loki

Query [application logs](../../../applications/README.md#application-logs) in
[Grafana](https://grafana.platform.scg.sh). Loki is ClusterIP-only, with no
public route or application-facing API. Its
[ingress policy](manifests/network-policy.yaml) allows traffic only from the
`loki`, `alloy`, and `monitoring` namespaces.

[Alloy's namespace filter](../alloy/README.md) determines what all Grafana users
can read. Loki authentication and multi-tenancy are disabled. Review access
before widening collection. Never log credentials, tokens, personal data, or
other secrets to stdout or stderr.

Loki retains logs for seven days on a single monolithic replica with the TSDB
v13 schema and filesystem storage. It requests a `40Gi` `local-data` volume and
retains its claim when the StatefulSet is scaled down or deleted. As with
Prometheus, this volume is node-local and unreplicated. Node loss can therefore
make logging unavailable or destroy retained logs. The PVC request is scheduling
metadata rather than a filesystem quota, so continue monitoring
`/var/mnt/data` capacity.

The lightweight deployment disables the gateway, caches, canary, and distributed
Loki components. The Pod uses the `RuntimeDefault` seccomp profile so that every
container satisfies the Namespace's restricted Pod Security policy.

Validate chart rendering and the storage, retention, network, and exposure
invariants with:

```bash
nix flake check
```

After an authorized rollout, verify the PVC binding, Loki readiness, Alloy write
success, Grafana queries, and the rate at which the node's data filesystem grows.
