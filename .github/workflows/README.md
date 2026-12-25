# Application delivery workflows

Call [`build-image.yaml`](build-image.yaml) from the **application repository**
to publish an image and update its lock here. Argo CD deploys changes committed
to this repository's `main`. Neither workflow needs cluster credentials.

## Branch and instance mapping

| Application repository event | Lock change |
| --- | --- |
| Push to `main` | Update production |
| Push to `testing` | Update testing |
| Open, reopen or synchronize a same-repository PR | Create or update a preview of GitHub's proposed merge commit |
| Close that PR | Remove the preview without building an image |

Other push branches, fork PRs and `pull_request_target` are unsupported.
If you run tests first, make sure PR closure still calls the workflow for cleanup.
[Preview code inherits testing values](../../applications/README.md#managed-secret-values);
use sandbox credentials.

## Application workflow

Automated Apply uses this repository's
[`GITHUB_TOKEN`](https://docs.github.com/en/actions/concepts/security/github_token#about-the-github_token)
to verify the source revision, PR state and artifact attestations. The source
repository must be publicly readable to that token. [GitHub Free only supports
artifact attestations for public repositories](https://docs.github.com/en/code-security/getting-started/github-security-features#artifact-attestations).
If either requirement isn't met, keep building and publishing images separately
and open a PR here to update the lock with the image digest and full source
commit for review. Don't disable verification or change repository visibility
just to enable automation.

1. Merge the [managed application](../../applications/README.md#managed-application)
   first. The workload must already exist in `meta.yaml` and the production
   lock. Add a complete testing lock before enabling pushes to `testing`.
1. Provide a root `Dockerfile` that builds for `linux/amd64` with the repository
   root as context. Arrange [registry access](#registry-configuration) and the
   two [GitHub App secrets](#dispatch-authorization).
1. Add the workflow below under `.github/workflows/` in the application repo.
   Replace the example `@` pin with a full commit SHA from this repository.
   Set `application` to the directory name. Use the workload key and untagged
   image repository from its production lock. Remove `build_args` if unused.

```yaml
name: Container

on:
  pull_request:
    types:
      - opened
      - reopened
      - synchronize
      - closed
  push:
    branches:
      - main
      - testing

permissions:
  attestations: write
  contents: read
  id-token: write
  packages: write

jobs:
  build-image:
    uses: SystemConsultantGroup/kubernetes/.github/workflows/build-image.yaml@0123456789abcdef0123456789abcdef01234567
    with:
      application: example
      workload: fe
      image: ghcr.io/systemconsultantgroup/kubernetes-example
      build_args: |
        NEXT_PUBLIC_OAUTH_CLIENT_ID=${{ vars.NEXT_PUBLIC_OAUTH_CLIENT_ID }}
    secrets:
      KUBERNETES_APP_ID: ${{ secrets.KUBERNETES_APP_ID }}
      KUBERNETES_APP_PRIVATE_KEY: ${{ secrets.KUBERNETES_APP_PRIVATE_KEY }}
```

Follow **Apply run** in the job summary. The caller waits for the Git update,
not deployment health. A successful run can also mean a newer commit or PR
state made the request stale, or that the lock already matched.

## Registry configuration

- `ghcr.io`: use the caller's `GITHUB_TOKEN` with `packages: write` as above.
- `docker.io`: also forward `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN` explicitly
  under `secrets`.

The workflow publishes a `sha-<commit>` tag for inspection. The lock references
the image by digest, never by tag.

## Build-time configuration

Pass public GitHub Actions variables in `build_args`, one `KEY=VALUE` per line.
For the example, declare `ARG NEXT_PUBLIC_OAUTH_CLIENT_ID` in the Dockerfile
stage running `next build`. Next.js compiles `NEXT_PUBLIC_*` values into the
browser bundle; changing them requires a rebuild.

**Never pass secrets in `build_args`**: image history or build metadata can
retain them. Use `meta.yaml` for non-sensitive runtime settings and
[Vault](../../applications/README.md#managed-secret-values) for runtime secrets.

## Dispatch authorization

**Platform owners:** install the GitHub App only on this Kubernetes repository.
Grant `Actions: write`, not contents write. Make `KUBERNETES_APP_ID` and
`KUBERNETES_APP_PRIVATE_KEY` available as Actions secrets to authorized callers.
The App token dispatches [`apply.yaml`](apply.yaml) and reads run status.

`apply.yaml` serializes requests in `instance-updates`. Its
[validation script](../scripts/apply.sh) checks the source repository against
the production lock and verifies current branch or PR state. For updates it
also checks the image repository and verifies build provenance against the
source commit and reusable workflow revision. Only the requested lock may
change. The apply workflow commits with its own `GITHUB_TOKEN`.
