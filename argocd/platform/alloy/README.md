# Alloy

If [application logs](../../../applications/README.md#application-logs) are
missing in Grafana, first check that the container writes to stdout or stderr.
Then check the **namespace**, not the Pod, for both labels:

```yaml
platform.scg.sh/application: <application>
platform.scg.sh/instance-type: production|testing|preview|custom
```

The ApplicationSets that discover `applications/` attach these labels to every
managed and custom application Namespace. Application Pods therefore require no
logging-specific labels. Pods in unlabeled platform and system Namespaces are
excluded.

Grafana Alloy runs as a DaemonSet. Check the Alloy Pod on the workload's node
for successful writes to [Loki](../loki/README.md). Each collector discovers
only Pods on its own node through the Kubernetes API, without host log mounts
or privileged Pod Security.

Loki streams receive bounded metadata labels: `cluster`, `namespace`,
`application`, `instance_type`, `pod`, `container`, and `container_runtime`.
`workload` is also present when a Pod has the `app.kubernetes.io/name` label.
Do not promote request IDs, user IDs, image digests, or other unbounded values
to Loki labels. Keep structured fields in the log line and parse them at query
time.

The chart's default RBAC is disabled. [Collector RBAC](manifests/rbac.yaml)
grants cluster-wide read access to namespaces, Pods, and Pod logs. The label
filter, not RBAC, limits which logs reach Loki. Alloy exposes Prometheus
metrics through a ClusterIP-only service with no public route.

After an authorized rollout, verify one Alloy Pod per schedulable node, successful
writes to Loki, and absence of platform namespace streams in Grafana.
