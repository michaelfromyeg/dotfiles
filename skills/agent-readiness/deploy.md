# Containers, infrastructure and releases

Load when the repo has a Dockerfile, IaC, Kubernetes manifests, or publishes build artifacts.

## Containers

- `hadolint` on every Dockerfile, in CI and pre-commit.
- Multi-stage builds; the final image contains only runtime artifacts.
- Base images pinned by digest (`FROM node:22-slim@sha256:...`), kept fresh by Renovate/Dependabot.
- Runs as a non-root `USER`; no secrets in layers (use build secrets: `RUN --mount=type=secret`).
- `.dockerignore` excludes `.git`, `node_modules`, `.env`, build caches.
- The image is built in CI on PRs (catches broken Dockerfiles before deploy) and scanned: `trivy image` or `grype`, failing on fixable high/critical.
- Local dev: `compose.yaml` that starts the app's dependencies with one command; healthchecks so `depends_on` waits properly.

## Infrastructure as code

- Terraform/OpenTofu: `terraform fmt -check -recursive`, `terraform validate`, `tflint`, and `trivy config` (tfsec now lives in trivy) in CI. `plan` output posted on PRs that touch infra; `apply` only from CI after merge.
- Provider and module versions pinned; `.terraform.lock.hcl` committed.
- State remote and locked; never committed.
- Config management (Ansible and similar): see [languages/ansible.md](languages/ansible.md).
- Kubernetes: `kubeconform` for manifests, `helm lint` and `helm template | kubeconform` for charts; resource requests/limits and probes set.

## Release artifacts

- Builds are reproducible from a tag in CI; no laptop releases.
- SBOM generated for shipped artifacts (`syft`, or the ecosystem's tool).
- Build provenance: `actions/attest-build-provenance` for binaries and images; trusted publishing (OIDC) to registries.
- Images and binaries signed where consumers verify them (cosign/sigstore).

## Deploys

- Deploys happen from CI on merge (or a tagged release), with a documented and tested rollback.
- Environments use GitHub environment protection (required reviewers, branch restrictions) for production. Settings change: ask.
- Preview deploys per PR for web apps when the platform supports it; e2e smoke tests run against them.
- Canary or progressive rollout for services with real traffic: ship to a small slice first, compare error rate and latency against the baseline, and roll back automatically on regression (Argo Rollouts, Flagger, the platform's built-in traffic splitting, or a feature flag percentage rollout). Smoke checks after every deploy at minimum.
