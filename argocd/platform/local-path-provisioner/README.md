# Local path provisioner

Use `local-data` only for workloads that can tolerate node-local availability
and provide their own replication or off-cluster backups. Volumes cannot move
to another node. The class is not the default; request it explicitly in the PVC
spec:

```yaml
storageClassName: local-data
```

With `WaitForFirstConsumer`, a claim can remain pending until a consuming Pod
is scheduled. Only `k8s` and `e2s` have provisioning paths, both under
`/var/mnt/data` on the Talos `data` user volume.

## Capacity and recovery

The reclaim policy is `Retain`. Deleting a claim does not erase its local data or
make its PersistentVolume automatically reusable. An operator must inspect and
clean retained data before deleting or replacing the PersistentVolume.

The requested PVC capacity is scheduling metadata, not an enforced hostPath
quota. A workload can consume more than its request up to the user volume's
available capacity. Monitor filesystem use and preserve shared headroom for
recovery, temporary data, and other retained claims.

Resetting Talos `STATE` and `EPHEMERAL` does not erase the separate user
volume, but loss or erasure of its data RAID destroys the local volumes.

## Provisioner changes

Before adding a node to `storageClass.allowedTopologies` and `nodePathMap` in
[values.yaml](values.yaml), verify its user volume, mount, and cross-node
Cilium connectivity as for E2S. Migrate retained claims before changing paths,
as was done for SCC's Vault claims on the previous `EPHEMERAL` path.

Rancher's Local Path Provisioner is pinned to an immutable upstream commit.
Readiness allows five seconds because the upstream one-second timeout caused
false negatives during successful provisioning. Liveness uses the upstream
check.
