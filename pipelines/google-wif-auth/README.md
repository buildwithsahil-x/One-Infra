# Google WIF auth (shared pipeline include)

Single include for all One Infra pipelines that need GCP credentials via Workload Identity Federation.

## Include

```yaml
include:
  - project: "other/technology-and-operations-cloud/one-infra/pipelines/google-wif-auth"
    file: "/google-wif-auth.yml"
    ref: "v0.2.0"
    inputs:
      name_prefix: "default"
      service_account: ""   # optional; empty → $SERVICE_ACCOUNT / SERVICE_ACCOUNT_<ENV>
      wif_job_role: "plan"  # optional; default "deploy"
```

Declares a visible job `"$name_prefix:wif"` in stage `auth` that:

1. Exchanges GitLab OIDC → STS → SA access token (with HTTP error bodies on failure)
2. Writes `gcp_oauth_access_token` (file artifact)
3. Writes `wif.env` (dotenv → `GOOGLE_OAUTH_ACCESS_TOKEN` for needed jobs)

Consumers must list stage `auth`. Plan/apply jobs `needs` the wif job (or a `:wif_apply` twin for a fresh token at apply time).

## CI variables

| Variable | Purpose |
|----------|---------|
| `WIF_POOL_AUDIENCE` | OIDC `id_tokens` audience |
| `WIF_POOL_PROVIDER` | STS token-exchange audience |
| `SERVICE_ACCOUNT` | Deploy SA email when input is empty |
| `ONE_INFRA_ENV_NAME` | Optional; resolves `SERVICE_ACCOUNT_<ENV>` / `PLAN_SERVICE_ACCOUNT_<ENV>` |
| `PLAN_SERVICE_ACCOUNT` / `PLAN_SERVICE_ACCOUNT_<ENV>` | Read-only plan SA, used when the job role is `plan` |
| `ONE_INFRA_WIF_ROLE` | `deploy` (default) or `plan`; set by `wif_job_role` on the visible job |
| `SKIP_WIF_AUTH` | Set `true` to skip (bootstrap only) |

## Plan and deploy identities

Read-only jobs (plan) run with role `plan` and use the plan service account,
which may be bound to every pipeline of the repository. The deploy service
account is only usable from protected refs (for example `main`), so merge
request pipelines cannot deploy even if `.gitlab-ci.yml` is changed. When no
plan variable exists, the plan role falls back to the deploy variables, which
keeps repositories stamped before this change working.

