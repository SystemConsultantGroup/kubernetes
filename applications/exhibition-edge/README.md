# Exhibition Edge Proxy

Custom Kustomize application that fronts `exhibition-production` for wildcard
subdomains under `*.exhibition.scg.sh`:

- TLS is terminated at `gateway-system/public` with `exhibition-wildcard-tls`.
- `HTTPRoute/exhibition-wildcard` forwards traffic to `exhibition-edge` on port
  `8082`, which proxies to `exhibition-frontend` in `exhibition-production` with
  original `Host` and forwarding headers preserved.

## Storage and rollout

The Caddy Deployment mounts `exhibition-edge-caddy-data` (`local-data`,
`ReadWriteOnce`) and runs with `replicas: 1` and `strategy.type: Recreate` so it
is ready for subsequent On-Demand TLS custom-domain routing.
