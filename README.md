# OCI OpenResty Gateway

A hardened, rootless **OpenResty OIDC Gateway** container image (`ghcr.io/joeckr/openresty`) built on `openresty:1.31.8.1-alpine-slim` with `lua-resty-openidc` and `curl`, paired with a reference Helm chart (`deploy/helm/`) compliant with rootless container standards and Kubernetes Pod Security Standards (`restricted`).

---

## Features

- **Dual OIDC Authentication Modes**:
  - **Web App Flow**: Browser requests authenticate via OIDC Authorization Code flow (`resty.openidc.authenticate`) backed by an Nginx shared-memory session store (`lua_shared_dict sessions 10m`).
  - **API Bearer Token Validation**: Requests carrying `Authorization: Bearer <token>` or `Accept: application/json` validate tokens locally via JWKS (`resty.openidc.bearer_jwt_verify`, default) or via OAuth 2.0 token introspection (`OIDC_BEARER_VALIDATION_METHOD=introspect`), exporting validated tokens to `$backend_auth_token`.
  - **CORS Preflight & RP-Initiated Logout**: `OPTIONS` requests pass through with `200 OK`, and `/logout` / `/logged_out/` endpoints are built in (`src/logout.conf`).
- **Rootless Multi-Stage Alpine Image**:
  - Installs `lua-resty-openidc` (`lua-resty-http`, `lua-resty-session`, `lua-resty-jwt`) in `openresty:alpine-fat` and copies only Lua runtime libraries into `openresty:alpine-slim`.
  - Executes as `USER 1031` with GID `0` (`g+rwX`) permissions on runtime/config paths, listens on port `8080`, auto-discovers `NGINX_RESOLVER` from `/etc/resolv.conf`, and includes modular `/etc/nginx/oidc/*.conf` routing.
- **Reusable Helm Chart (`deploy/helm/`)**:
  - Deploys `openresty-gateway` with Kubernetes PSS `restricted` defaults (`runAsNonRoot: true`, `fsGroup: 1031`, `capabilities.drop: ["ALL"]`, `seccompProfile: RuntimeDefault`, `automountServiceAccountToken: false`) and flexible `existingSecret` / chart-managed secret wiring.
- **Structured Documentation (`docs/`)**:
  - Dedicated guides for Helm chart consumption, hardened security architecture, and 3-tier validation.
- **Environment & Tooling (`mise` & `hk`)**:
  - `mise.toml`: Pinned tool versions (`helm`, `trivy`, `hadolint`, `shellcheck`, `betterleaks`, `addlicense`, `actionlint`, `zizmor`, `hk`, `pkl`, `tombi`, `yamllint`) and task aliases.
  - `hk.pkl`: Git hooks and checks enforcing Conventional Commits, branch protection, secret scanning, Dockerfile/shell/Helm linting, Trivy IaC config scanning, and workflow security audits.
- **GitHub Actions CI (`.github/workflows/`)**:
  - Reusable workflows powered by [`joeckr/ci-templates`](https://github.com/joeckr/ci-templates) (`v1.25.0`):
    - `lint.yml`: `actionlint`, `commitlint`, `hadolint`, and `shellcheck`.
    - `security.yml`: `betterleaks`, `sbom`, `trivy-fs`, `trivy-config` (`deploy/`), and `zizmor`.
    - `trivy-image.yml`: Scheduled weekly CVE scan of `ghcr.io/joeckr/openresty:latest`.
    - `release.yml` & `test_release.yml`: Automated Semantic Versioning (including Dependabot bumps), `deploy/helm/Chart.yaml` version syncing, multi-arch OCI image builds/attestations, and PR dry-run checks.
    - `cleanup-ghcr.yml` & `dependabot-auto-merge.yml`: Scheduled GHCR untagged package cleanup and automated Dependabot PR merging.

---

## Documentation

Extended guides live under [`docs/`](docs/README.md):

- [Helm Chart & Configuration](docs/chart.md) — Consuming the image and Helm chart from `lab-*` repos, OIDC & Bearer token environment variables, `existingSecret` wiring, and chart values.
- [Security & Hardened Architecture](docs/security.md) — Multi-stage rootless Dockerfile design, `USER 1031` / GID `0`, PSS `restricted` compliance matrix, and hardened Podman setup.
- [Testing & Validation](docs/testing.md) — 3-tier validation across Compose (`compose.yml`/`compose.upstream.yml`), `podman play kube`, live Kubernetes `helm install`, and Trivy scanning.

---

## Directory Structure

```text
.
├── .github/
│   ├── dependabot.yml
│   ├── FUNDING.yml
│   └── workflows/
│       ├── cleanup-ghcr.yml         # Weekly GHCR untagged image cleanup
│       ├── dependabot-auto-merge.yml
│       ├── lint.yml                 # actionlint, commitlint, hadolint, shellcheck
│       ├── release.yml              # Semantic release and multi-arch OCI image build
│       ├── security.yml             # betterleaks, sbom, trivy-fs, trivy-config, zizmor
│       ├── test_release.yml         # PR dry-run for release, Helm packaging, and OCI build
│       └── trivy-image.yml          # Weekly CVE scan of published image
├── deploy/
│   └── helm/
│       ├── Chart.yaml               # Helm chart definition (openresty-gateway)
│       ├── values.yaml              # Default configuration values
│       ├── .helmignore              # Ignore rules for chart packaging
│       └── templates/               # Kubernetes manifests (Deployment, Service, Secret)
├── docs/
│   ├── README.md                    # Documentation index
│   ├── chart.md                     # Chart usage, OIDC env vars, and secret wiring
│   ├── security.md                  # Rootless architecture, PSS compliance, and Podman setup
│   └── testing.md                   # 3-tier validation and Trivy scanning guide
├── src/
│   ├── client.conf                  # Default static location block (/) serving /usr/share/nginx/html
│   ├── entrypoint.sh                # Resolver discovery, envsubst templating, OpenResty launcher
│   ├── index.html                   # Default landing page (/usr/share/nginx/html/index.html)
│   ├── logout.conf                  # OIDC /logout and /logged_out/ location blocks
│   ├── nginx.conf                   # Core OpenResty config with /tmp/nginx/* temp paths
│   └── oidc.conf                    # Port 8080 server block with Lua OIDC & Bearer validation
├── Dockerfile                       # Multi-stage openresty:1.31.8.1-alpine-slim OIDC gateway
├── compose.yml                      # Local Compose stack building and running the gateway
├── compose.upstream.yml             # Baseline Compose stack using upstream openresty-alpine-fat
├── hk.pkl                           # hk git hooks and checks configuration
├── mise.toml                        # Mise tools and tasks
└── README.md
```

---

## Quick Start & Tasks

### Setup

```bash
# Install tools, git hooks, and repository settings
mise run install
```

### Available Tasks

Run tasks with `mise run <task>`:

| Task | Description | Command |
|---|---|---|
| `install` | Install tools, set up git hooks, and apply GitHub repo settings | `hk install --mise` (depends on `repo-settings`) |
| `repo-settings` | Enable delete-branch-on-merge, security alerts, and branch ruleset via `gh` | `gh repo edit ...` |
| `hk` (or `check`) | Run all linters and hook checks | `hk check --all` |
| `build` | Build local test container image for `linux/amd64` | `podman buildx build --platform linux/amd64 -t ghcr.io/joeckr/openresty:test . --load` |
| `compose` | Build and start local container stack with Podman Compose | `podman compose up -d --build` |
| `down` | Stop local Podman Compose stack | `podman compose down` |
| `logs` | View Podman Compose logs | `podman compose logs -f` |
| `play` | Render chart and test manifests locally with Podman Play Kube | `podman play kube rendered.yaml --publish-all` |
| `play-d` | Stop and remove Podman Play Kube pods | `podman play kube rendered.yaml --down` |
| `helm-d` | Build Helm chart dependencies | `helm dependency build deploy/helm/` |
| `helm-l` | Lint Helm chart | `helm lint deploy/helm/` |
| `helm-t` | Render Helm chart templates to `rendered.yaml` | `helm template test deploy/helm/ > rendered.yaml` |
| `helm-i` | Install Helm chart to current Kubernetes cluster | `helm install test deploy/helm/` |
| `helm-u` | Uninstall Helm chart release from cluster | `helm uninstall test` |
| `trivy-config` | Scan `deploy/` for IaC misconfigurations | `trivy config --severity CRITICAL,HIGH --exit-code 1 deploy` |
| `trivy-fs` | Scan repository filesystem for security vulnerabilities | `trivy fs .` |
| `trivy-i` | Build and scan the container image with Trivy | `trivy image ghcr.io/joeckr/openresty:test` |

---

## Conventional Commits & Releases

Commits must follow the [Conventional Commits](https://www.conventionalcommits.org/) specification:
- `feat: add new feature` -> Triggers a **minor** release (e.g., `v0.3.0` -> `v0.4.0`).
- `fix: resolve issue` -> Triggers a **patch** release (e.g., `v0.3.0` -> `v0.3.1`).
- `feat!: breaking change` -> Triggers a **major** release.
- `chore:`, `docs:`, `ci:`, `test:`, `refactor:` -> Maintenance changes (no release bump).

Upon merging to `main`, the `release.yml` workflow automatically computes the next version, updates `version` and `appVersion` in `deploy/helm/Chart.yaml`, creates a Git tag, publishes a GitHub Release, and builds and pushes the signed multi-arch `ghcr.io/joeckr/openresty` OCI image.

## Support

If you find this project useful, consider supporting my work on [Ko-fi](https://ko-fi.com/joeckr):

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/joeckr)

## License

Licensed under the Apache License, Version 2.0. Please refer to the [LICENSE](LICENSE) file for details. This license applies to the repository files (Dockerfiles, scripts, configurations, and Helm charts); upstream software packaged inside the container image retains its respective license (documented in the published SBOM).
