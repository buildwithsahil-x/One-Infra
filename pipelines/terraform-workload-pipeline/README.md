# Terraform workload pipeline

| File | When |
|------|------|
| `terraform-workload-pipeline.yml` | `pipeline_layout = "directories"` — one include per `envs/{env}` |
| `terraform-workload-branch-pipeline.yml` | `pipeline_layout = "branches"` — single root; env = Git branch |

WIF auth comes from the shared [`google-wif-auth`](https://carrefour-be.gitlab.host/other/technology-and-operations-cloud/one-infra/pipelines/google-wif-auth) include. Callers export `SERVICE_ACCOUNT` from `SERVICE_ACCOUNT_<ENV>` before the auth step.

## Directories layout

```yaml
include:
  - project: "other/technology-and-operations-cloud/one-infra/pipelines/terraform-workload-pipeline"
    file: "/terraform-workload-pipeline.yml"
    ref: "v0.3.0"
    inputs:
      working_directory: "envs/dev"
      state_name: "dev"
      name_prefix: "dev"
```

Each environment has two identities, both stamped by the landing-zone module:

- **Plan** (`PLAN_SERVICE_ACCOUNT_<ENV>`, read-only): used by `<env>:wif` and `<env>:plan`, also on merge requests.
- **Deploy** (`SERVICE_ACCOUNT_<ENV>`, protected variable): used only by the manual `<env>:apply` on the default branch. WIF lets only pipelines on the protected default branch impersonate it.

`<env>:apply` runs in the GitLab environment `<env>`, so protected-environment rules (who may deploy, required approvals) apply to it. Plan jobs do not use an environment.

## Branches layout

```yaml
include:
  - project: "other/technology-and-operations-cloud/one-infra/pipelines/terraform-workload-pipeline"
    file: "/terraform-workload-branch-pipeline.yml"
    ref: "v0.3.0"
```

Requires CI/CD variables:

- `APP_NAME` — app slug (stamped by the LZ module)
- `PLAN_SERVICE_ACCOUNT_<ENV>` and `SERVICE_ACCOUNT_<ENV>` for each environment branch (e.g. `_DEV`), stamped by the LZ module

State, `project_id` (`pj-becfr-<APP_NAME>-<env>`), and **var-file** are derived from the environment branch (or MR target branch). Plan uses the plan identity; the manual apply uses the deploy identity, which WIF only allows from the protected environment branch.

Do not use a shared `terraform.tfvars` for env-specific values — it would apply on every branch.

The deploy SA is bound in WIF to the environment **branch** principal (`<gitlab project id>::<branch>`).

## CI variables

| Variable | Where | Purpose |
|----------|--------|---------|
| `WIF_POOL_AUDIENCE` | project (LZ bootstrap) | GitLab OIDC id_token audience |
| `WIF_POOL_PROVIDER` | project (LZ bootstrap) | STS audience for token exchange |
| `PLAN_SERVICE_ACCOUNT_<ENV>` | project (per env) | Read-only plan SA email |
| `SERVICE_ACCOUNT_<ENV>` | project (per env, protected) | Deploy SA email; ENV = uppercase env token, hyphens → underscores |
| `APP_NAME` | stamped (branches) | App slug for project/state derivation |
| `SKIP_WIF_AUTH` | optional | Set `true` to skip WIF (bootstrap only) |
