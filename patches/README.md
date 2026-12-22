# Talos machine patches

Every node in [cluster state](../state.yaml) needs a matching `<node>.yaml`.
Talos installation and `k apply` combine it with both shared patches to generate
a control-plane machine configuration.

> [!CAUTION]
> `k apply` validates all configurations first, then reconfigures **every
> declared node** without prompting. It has no dry-run mode. Review node
> addresses and disk selectors before [applying changes](../scripts/k.commands/apply.md).

## Files

| File | Scope |
| --- | --- |
| `worker.yaml` | Shared worker settings, including scheduling workloads on control-plane nodes |
| `cilium.yaml` | Shared Cilium prerequisites: no Talos CNI and no kube-proxy |
| `<node>.yaml` | Node-specific hostname, DNS resolvers, disk selectors, and user volumes |

A patch alone doesn't activate a node. Commented-out entries in `state.yaml`
are ignored. Keep credentials in [encrypted Talos secrets](../secrets/README.md),
not in patches.

## Disk selectors

`machine.install.diskSelector.wwid` selects the system disk.
Verify the WWID on the target machine before installation or apply.
Replace placeholders such as `REPLACE_WITH_E1S_SYSTEM_DISK_WWID` before enabling
a node.

The `scc` and `e2s` patches also declare partition-based Talos user volumes
named `data` from their selected disks, mounted at `/var/mnt/data`. The selectors
use stable WWIDs and request growth into each disk's available space. Verify live
Talos volume and mount status before assigning workloads to either path.

## DNS server address on e2s

`e2s.yaml` adds `115.145.172.17/24` to `eno1` using a Talos `LinkConfig`.
This is a fixed secondary address for the DNS server, not a failover VIP.
The existing platform-provided `115.145.172.19/24` remains the management
address in `state.yaml`; the patch does not replace it or the default route.

Before applying, confirm that `115.145.172.17` is reserved for e2s and is not
in use elsewhere. Assigning the address alone does not expose a Kubernetes
Service: the DNS server must also accept traffic to it on UDP and TCP port 53,
with the appropriate workload networking and firewall rules.

## DNS resolvers

Each node patch contains a Talos `ResolverConfig` that sets `8.8.8.8` and
`8.8.4.4` as the only nameservers. Talos 1.13 uses this configuration instead
of its defaults or nameservers received from DHCP or the platform, and also
propagates the nameservers to Kubernetes DNS.

Repository checks require the same two entries in every node patch.
