# Reference Helm Chart & Configuration

The reference Helm chart in [`deploy/helm/`](../deploy/helm/) demonstrates deploying the hardened **OCI OpenResty Gateway** (`ghcr.io/joeckr/openresty`) to Kubernetes (and renders cleanly to Podman Play Kube) with Pod Security Standards (`restricted`) defaults, HTTP `livenessProbe`/`readinessProbe` checks on `/`, and flexible secret wiring.

> **Note**: This chart is maintained as a **reference chart only** — CI validates packaging via `dry-run: true` in both `test_release.yml` and `release.yml`, and does not publish the chart to GHCR.

---

## Consuming from `lab-*` Repositories

1. **Directly referencing the OCI image** (`ghcr.io/joeckr/openresty:<version>`) in a custom workload or `compose.yml`, mounting route or reverse-proxy snippets into `/etc/nginx/oidc/*.conf` (included automatically by `src/oidc.conf` alongside `src/client.conf` and `src/logout.conf`). Downstream locations can forward the validated `$backend_auth_token` variable to upstream APIs.
2. **Using [`deploy/helm/`](../deploy/helm/) as a reference template** (`openresty-gateway`, including configurable `app.livenessProbe` and `app.readinessProbe` on port `8080`):
   - Chart metadata (`version` and `appVersion` in [`deploy/helm/Chart.yaml`](../deploy/helm/Chart.yaml)) is automatically kept in sync with semantic releases.
   - When `app.tag` is left empty (`""`), the Deployment defaults to `.Chart.AppVersion`, keeping the container image tag aligned with the chart version.

```sh
# Install directly from the local chart with custom values
helm install openresty-gateway deploy/helm/ -f my-values.yaml
```

---

## Configuration & Environment Variables

The gateway is configured at runtime via environment variables passed through `app.env` (for non-sensitive settings) or `secret` (for OIDC credentials):

| Variable | Default | Description |
|---|---|---|
| `OIDC_ENABLED` | *(unset / `"false"` in chart)* | Set to `"true"` to enforce OIDC authentication and Bearer token validation. When unset or not `"true"`, requests bypass OIDC checks. |
| `OIDC_ISSUER` | *(required when enabled)* | Base OIDC issuer URL (e.g., `https://idp.example.com/realms/main`). `/.well-known/openid-configuration` is appended automatically. |
| `OIDC_CLIENT_ID` | *(required when enabled)* | OIDC relying party client ID. |
| `OIDC_CLIENT_SECRET` | *(required when enabled)* | OIDC relying party client secret. |
| `OIDC_REDIRECT_URI` | *(required when enabled)* | Base application URL (e.g., `https://app.example.com`). `/redirect_uri` and `/logged_out/` are appended automatically. |
| `OIDC_SSL_VERIFY` | *(required when enabled)* | Set to `"yes"` or `"no"` to control TLS certificate verification against the OIDC discovery/token endpoints. |
| `OIDC_SESSION_SECRET` | *(required when enabled)* | Secret string used by `lua-resty-session` to encrypt session cookies. |
| `OIDC_COOKIE_SECURE` | `"false"` | Set to `"true"` to mark session cookies `Secure` (HTTPS-only). |
| `OIDC_BEARER_VALIDATION_METHOD` | `"jwt"` | Method for validating Bearer tokens: `"jwt"` (local JWKS signature & claims validation via `resty.openidc.bearer_jwt_verify`) or `"introspect"` (outbound OAuth 2.0 introspection call). |
| `NGINX_RESOLVER` | First `nameserver` in `/etc/resolv.conf` | DNS resolver IP injected by `src/entrypoint.sh` into `resolver ${NGINX_RESOLVER} valid=30s;`. |

### Authentication & Routing Behavior

- **Web App Flow**: Browser requests authenticate via OIDC Authorization Code flow (`resty.openidc.authenticate`) backed by Nginx shared-memory dictionaries (`sessions 10m`, `discovery 1m`, `jwks 1m`, `introspection 10m`).
- **API Bearer Token Validation**: Requests carrying `Authorization: Bearer <token>` or `Accept: application/json` validate tokens via JWKS (`jwt`) or OAuth 2.0 introspection (`introspect`) and export the header to `$backend_auth_token`.
- **CORS Preflight Pass-Through**: `OPTIONS` requests immediately return `200 OK` prior to OIDC checks.
- **RP-Initiated Logout**: Built-in `/logout`, `/logged_out`, and `/logged_out/` routes (`src/logout.conf`).

---

## Secret Wiring (`existingSecret` vs Chart-Managed)

The chart supports injecting sensitive environment variables (such as `OIDC_CLIENT_SECRET` and `OIDC_SESSION_SECRET`) via `envFrom.secretRef`:

- **Externally managed secret (recommended for clusters / External Secrets Operator)**:
  ```yaml
  secret:
    create: false
    existingSecret: "openresty-gateway-oidc"
  ```
  When `secret.existingSecret` is set, the chart does not render `templates/secret.yaml` and mounts the named Kubernetes `Secret` directly via `envFrom`.

- **Chart-managed secret (local / lab prototyping)**:
  ```yaml
  secret:
    create: true
    existingSecret: ""
    data:
      OIDC_ENABLED: "true"
      OIDC_ISSUER: "https://idp.example.com/realms/main"
      OIDC_CLIENT_ID: "openresty-gateway"
      OIDC_CLIENT_SECRET: "replace-me"
      OIDC_REDIRECT_URI: "https://app.example.com"
      OIDC_SSL_VERIFY: "yes"
      OIDC_SESSION_SECRET: "replace-me"
      OIDC_COOKIE_SECURE: "true"
  ```
  When `secret.create: true` and `existingSecret` is empty, the chart creates `<app.name>-secret` and adds a `checksum/secret` pod annotation so updates trigger a rolling restart.

---

## Key Values Reference

See [`deploy/helm/values.yaml`](../deploy/helm/values.yaml) for the complete default configuration:

| Value | Default | Description |
|---|---|---|
| `app.name` | `openresty-gateway` | Deployment name, container name, and `app` label. |
| `app.image` | `ghcr.io/joeckr/openresty` | OCI container image repository. |
| `app.tag` | `""` | Image tag override (defaults to `.Chart.AppVersion`). |
| `app.pullPolicy` | `IfNotPresent` | Image pull policy. |
| `app.replicaCount` | `1` | Number of pod replicas. |
| `app.port` | `8080` | Unprivileged container listening port. |
| `app.env` | `[{ name: OIDC_ENABLED, value: "false" }]` | Non-sensitive container environment variables. |
| `app.resources.limits` | `cpu: 250m`, `memory: 256Mi` | Container CPU and memory limits. |
| `app.podSecurityContext` | `runAsNonRoot: true`, `fsGroup: 1031`, `seccompProfile: RuntimeDefault` | Pod-level PSS `restricted` security context (image sets `USER 1031`). |
| `app.securityContext` | `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: false`, `capabilities.drop: [ALL]` | Container-level security context (see [Security](security.md) for `readOnlyRootFilesystem` rationale). |
| `app.podAnnotations` | `{}` | Optional additional pod template annotations. |
| `app.tolerations` | `control-plane` & `master` `NoSchedule` | Default single-node / lab cluster tolerations. |
| `service.name` | `openresty-gateway` | Kubernetes `Service` name. |
| `service.type` | `NodePort` | Kubernetes `Service` type (`ClusterIP`, `NodePort`, `LoadBalancer`). |
| `service.port` | `8080` | Exposed `Service` port targeting `app.port`. |
| `secret.create` | `false` | Create a chart-managed `Opaque` `Secret` from `secret.data`. |
| `secret.existingSecret` | `""` | Name of an existing `Secret` to mount via `envFrom`. |
| `secret.data` | `{}` | Key/value pairs written to `stringData` when `secret.create: true`. |
