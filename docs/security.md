# Security & Hardened Architecture

Standard `openresty` images run as `root` by default, do not bundle OpenID Connect (OIDC) Lua modules in the minimal `alpine-slim` variant, and require permission adjustments to run under arbitrary non-root UIDs in restricted Kubernetes clusters and rootless Podman environments.

---

## Rootless Multi-Stage Dockerfile Architecture

The [`Dockerfile`](../Dockerfile) produces a minimal, hardened image designed to build and run cleanly without root privileges:

- **Minimal Alpine Footprint (Multi-Stage Build)**: Installs `lua-resty-openidc` (and dependencies `lua-resty-http`, `lua-resty-session`, `lua-resty-jwt`) via `luarocks` in `docker.io/openresty/openresty:1.31.8.1-alpine-fat`, then copies only `/usr/local/openresty/luajit/lib/lua/5.1` and `/usr/local/openresty/luajit/share/lua/5.1` into `docker.io/openresty/openresty:1.31.8.1-alpine-slim` without shipping compiler toolchains or Luarocks.
- **Non-Root User (`USER 1031`)**: The container executes as `USER 1031` so it never runs as UID `0` and avoids Nginx's root `chown()` behavior on temp directories.
- **Arbitrary Dynamic UIDs / GID `0` Permissions**: Runtime configuration and temp directories (`/tmp/nginx`, `/var/run/openresty`, `/usr/local/openresty/nginx/logs`, `/usr/local/openresty/nginx/conf`, `/etc/nginx/conf.d`, `/etc/nginx/oidc`) are assigned to group `0` (`chgrp -R 0`) with `chmod -R g+rwX` so any dynamic non-root UID in GID `0` can start OpenResty and write rendered configs/temp files.
- **Unprivileged Ports & Ephemeral Temp Paths**: OpenResty listens on port `8080` (`> 1024`), writes its PID file to `/tmp/nginx.pid`, stores all `*_temp_path` buffers under `/tmp/nginx/*`, and logs to `/dev/stdout` and `/dev/stderr`, allowing all Linux capabilities (`ALL`) to be dropped.

---

## Kubernetes PSS `restricted` Standards & Compliance Matrix

The Helm chart in [`deploy/helm/`](../deploy/helm/) enforces hardened pod defaults:

- **Non-Root Execution**: `podSecurityContext.runAsNonRoot: true`, `fsGroup: 1031`, paired with `USER 1031` in the container image.
- **Drop All Capabilities**: `securityContext.capabilities.drop: ["ALL"]`.
- **No Privilege Escalation**: `securityContext.allowPrivilegeEscalation: false`.
- **RuntimeDefault Seccomp**: `podSecurityContext.seccompProfile.type: RuntimeDefault`.
- **Credential Protection**: `automountServiceAccountToken: false` on the pod spec.
- **Read-Only Root Filesystem (`KSV-0014`)**: `securityContext.readOnlyRootFilesystem` is intentionally kept `false` and scoped in [`.trivyignore.yaml`](../.trivyignore.yaml) (loaded via [`trivy.yaml`](../trivy.yaml)) to `templates/deployment.yaml`. `src/entrypoint.sh` renders `nginx.conf.template` -> `/usr/local/openresty/nginx/conf/nginx.conf` (co-located with baked-in `mime.types` and `nginx.conf.template`) and `oidc.conf.template` -> `/etc/nginx/conf.d/oidc.conf` (co-located with `oidc.conf.template`). Mounting `emptyDir` volumes over those directories would mask the templates and `mime.types`.

### Compliance Matrix

| Security Dimension | Restricted Standard Requirement | Implementation in This Repo |
|---|---|---|
| **Build Execution** | Unprivileged / rootless builder compatible | Multi-stage build runs cleanly via rootless Podman/Buildah (`mise run build` / `mise run compose`) |
| **User ID** | Non-root UID (`runAsNonRoot: true`) / dynamic UID | `USER 1031` in `Dockerfile` + `runAsNonRoot: true` and `fsGroup: 1031` in `deploy/helm/values.yaml` |
| **Group Permissions** | GID `0` (`root` group) with `g+rwX` | `chgrp -R 0` & `chmod -R g+rwX` on `/tmp/nginx`, `/var/run/openresty`, `/usr/local/openresty/nginx/{logs,conf}`, `/etc/nginx/{conf.d,oidc}` |
| **Capabilities** | Must drop `ALL` capabilities | `capabilities.drop: ["ALL"]` in `deploy/helm/` |
| **Privilege Escalation** | Prohibited (`allowPrivilegeEscalation: false`) | Configured in Helm `securityContext` |
| **Seccomp Profile** | `RuntimeDefault` or `Localhost` | `seccompProfile: { type: RuntimeDefault }` |
| **Service Account Token** | Disabled unless required | `automountServiceAccountToken: false` in pod spec |
| **Port Binding** | Unprivileged (`> 1024`) | Listens on port `8080` (`EXPOSE 8080`) |
| **Root Filesystem** | Scoped exception (`KSV-0014`) | `readOnlyRootFilesystem: false` (documented in `.trivyignore.yaml` because `entrypoint.sh` writes rendered configs alongside baked-in templates and `mime.types`) |

---

## Local Environment & Hardened Podman Setup

To ensure containerized applications and Helm charts tested locally run cleanly when deployed to hardened Kubernetes environments, this repository is designed to be used alongside the Podman configuration in [joeckr/dotfiles](https://github.com/joeckr/dotfiles).

The dotfiles repository provides a centralized [`containers.conf`](https://github.com/joeckr/dotfiles/blob/main/containers/containers.conf) (deployed to `~/.config/containers/containers.conf`) that configures Podman to enforce rootless and hardened container runtime restrictions in testing:

| Security Rule | Podman Configuration | Description |
|---|---|---|
| **Random UID (`MustRunAsRange`)** | `userns = "auto"` | Allocates dynamic subordinate UID/GID ranges from `/etc/subuid` and `/etc/subgid`. Containers run unprivileged without mapping host root. |
| **Drop Capabilities** | `default_capabilities = ["NET_BIND_SERVICE"]` | Drops standard root capabilities (`CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `SETUID`, `SETGID`, `SYS_CHROOT`, etc.) and permits only `NET_BIND_SERVICE`. |
| **Disallow Privileged** | `privileged = false` | Disallows privileged container execution by default. |
| **Seccomp Profile** | `seccomp_profile = "/usr/share/containers/seccomp.json"` | Enforces the runtime default seccomp profile (`RuntimeDefault`). |
| **Namespace Isolation** | `cgroupns`, `ipcns`, `pidns`, `utsns = "private"` | Enforces private container namespaces (host namespaces are forbidden in restricted profiles). |

### macOS Podman Machine Integration

On macOS, the dotfiles installer script (`brew/podman.sh`) automates the machine lifecycle:

1. Deploys `containers/containers.conf` to `~/.config/containers/containers.conf` on the host.
2. Initializing `podman machine init` automatically mounts `~/.config/containers` into `/etc/containers` inside the Fedora CoreOS VM.
3. Automatically symlinks `/etc/containers/containers.conf` to the VM user's config (`~core/.config/containers/containers.conf`) and restarts the Podman API service so all container executions immediately enforce these constraints.
