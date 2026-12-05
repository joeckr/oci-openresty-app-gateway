# Documentation

Detailed documentation for the **OCI OpenResty Gateway** image and Helm chart lives in this directory, keeping the root [`README.md`](../README.md) focused on a high-level overview and quick start.

## Contents

- [Helm Chart & Configuration](chart.md) — Consuming the `ghcr.io/joeckr/openresty` OCI image and `deploy/helm/` chart from `lab-*` repos, OIDC & Bearer token environment variables, `existingSecret` wiring, and key chart values.
- [Security & Hardened Architecture](security.md) — Multi-stage rootless Dockerfile design, `USER 1031` / arbitrary UID & GID `0` permissions, Kubernetes Pod Security Standards (`restricted`) compliance matrix, `KSV-0014` scoping, and hardened Podman setup.
- [Testing & Validation](testing.md) — 3-tier validation workflow across local Compose (`compose.yml` and `compose.upstream.yml`), `podman play kube`, live Kubernetes `helm install`, plus Trivy image and IaC scanning.
