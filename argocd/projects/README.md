# Argo CD projects

Treat AppProject changes as authorization changes. Both projects deploy to
the local cluster and allow any destination namespace.

| Project | Allowed sources | Allowed resources |
| --- | --- | --- |
| [applications](applications.yaml) | This repository only | All namespaced kinds; only `Namespace` at cluster scope |
| [platform](platform.yaml) | This repository and listed upstream repositories | All namespaced and cluster-scoped kinds |

The `applications` project must accommodate generated namespaces. **It does
not isolate applications from one another.** Repository checks and platform
review must ensure custom applications target only their own namespace and
don't gain platform-only access.

Add only the sources, destinations, and kinds a component needs. Keep both
projects in sync wave `0`, before ApplicationSets and platform Applications.
