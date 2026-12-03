# Terraform factory pipeline

Used by:

- `factories/*` and `master-project` (**single** layout: one root, `name_prefix=default`, state `default`)
- Stamped factory landing zones without state groups (same)
- Stamped factory landing zones with **state groups** (one Terraform root per group directory, one GitLab state per `<group>/<id>.tfvars`)

There is **no** factory branch pipeline. Workload-only branch CI remains separate.

## Layouts

### Single (control plane, folder-scoped factories)

```yaml
include:
  - project: "other/technology-and-operations-cloud/one-infra/pipelines/terraform-factory-pipeline"
    file: "/terraform-factory-pipeline.yml"
    ref: "v0.5.0"
    inputs:
      working_directory: "."
      state_name: "default"
      name_prefix: "default"
```

### State groups (factories with many targets)

A state group is a top-level directory with its own Terraform root. Every `<group>/<id>.tfvars` in it is one state, where `<id>` is the target ID (for example a GCP project ID or a folder number).

```
projects/                  # state group "projects"
  main.tf variables.tf ... # root, declares variable "target_id"
  pj-becfr-app-dev.tfvars
folders/                   # state group "folders"
  main.tf variables.tf ...
  936957120215.tfvars
modules/                   # optional shared code used by the group roots
```

| Item | Value |
|------|-------|
| GitLab state, job prefix | `<group>-<id>` |
| Root variable `target_id` | `<id>` (the file stem; not repeated inside the file) |
| GitLab environment of the apply job | `<group>` (protect it to require approvals for every state in the group) |
| Apply lock (`resource_group`) | per state |

Parent include (stamped by `landing-zone-factory` when `state_groups` is set):

```yaml
include:
  - project: "other/technology-and-operations-cloud/one-infra/pipelines/terraform-factory-pipeline"
    file: "/terraform-factory-state-groups-parent.yml"
    ref: "v0.5.4"
    inputs:
      state_groups: "projects folders"
      pipeline_ref: "v0.5.4"
      # Set true on roots that also use the GitLab Terraform provider (such as landing-zone-factory):
      # require_gitlab_token: true
```

The parent pipeline:

1. Runs `fmt` once and `validate` per group root (`terraform init -backend=false`)
2. Selects states from the git diff:
   - `<group>/<id>.tfvars` changed: that state
   - any other file under `<group>/` changed (`.tf`, lock file, ...): every state in that group (`.md` and `.example` files are ignored)
   - `modules/**` or `.gitlab-ci.yml` changed: every state in every group
   - `FACTORY_PLAN_ALL=true`, or no usable diff base: every state in every group
3. Triggers a child pipeline with two jobs per selected state, `<group>-<id>:plan` and `<group>-<id>:apply`. The job templates live in `terraform-factory-state-jobs.yml`, included once, so the number of includes does not grow with the number of states

In the child pipeline:

- Every job requests its own GCP token (plan: `PLAN_SERVICE_ACCOUNT`; apply: `SERVICE_ACCOUNT`, protected default branch only)
- A plan with changes ends with a warning (exit code 2, allowed to fail), so the states to apply stand out when every state is planned
- Apply is manual on the default branch and does not block the pipeline. Apply the states whose plan shows a warning

Day-2: add `<group>/<id>.tfvars` and merge. No `.gitlab-ci.yml` edit.

#### Removing a target

Deleting a `.tfvars` file does **not** destroy its resources. The pipeline only prints a note, and the GitLab state stays. To remove a target:

1. Empty the file (remove every resource from it) and merge
2. Run the apply for that state
3. Delete the file in a follow-up merge request

#### Limits

A plan of every state creates two jobs per state (for example 460 jobs for 230 projects). If an instance administrator has set a maximum number of jobs per pipeline, it must stay above that. Plans queue on the available runners.

## Include inputs (`terraform-factory-pipeline.yml`, single layout)

| Input | Default | Purpose |
|-------|---------|---------|
| `working_directory` | `.` | Terraform root |
| `state_name` | `default` | GitLab HTTP state name |
| `name_prefix` | `default` | Job name prefix |
| `var_file` | `""` | Optional `-var-file`, relative to `working_directory` (state group child pipelines) |
| `skip_change_rules` | `false` | Skip `rules:changes` (child pipelines) |
| `run_fmt_validate` | `true` | Set `false` in child pipelines (parent already validated) |
| `require_gitlab_token` | `false` | Require `GITLAB_TOKEN` for GitLab provider |
| `plan_on_merge_requests` | `true` | Set `false` when the plan needs credentials that merge request pipelines do not get (for example a protected `GITLAB_TOKEN`). Merge requests then run only `fmt` and `validate`; the plan runs on the default branch before the manual apply |

State group roots must declare `variable "target_id"`; the parent sets it to the tfvars file stem.

## CI variables

| Variable | Where | Purpose |
|----------|--------|---------|
| `WIF_POOL_AUDIENCE` | project (LZ bootstrap) | GitLab OIDC id_token audience |
| `WIF_POOL_PROVIDER` | project (LZ bootstrap) | STS audience for token exchange |
| `PLAN_SERVICE_ACCOUNT` | project | Read-only plan SA email (set at LZ bootstrap); used by `:wif` / `:plan`, also on merge requests |
| `SERVICE_ACCOUNT` | project (protected) | Deploy SA email (set at LZ / project bootstrap); used only by `:apply` |
| `GITLAB_PLAN_TOKEN` | project (optional) | Read-only (`read_api`) GitLab token used by `:plan` on roots with `require_gitlab_token: true` (falls back to `GITLAB_TOKEN`) |
| `GITLAB_TOKEN` | project (protected, optional) | Write (`api`) GitLab token used by `:apply` on roots with `require_gitlab_token: true` |
| `SKIP_WIF_AUTH` | optional | Set `true` to skip WIF (bootstrap only) |
| `FACTORY_PLAN_ALL` | optional | State groups parent: plan every state in every group |

WIF auth comes from the shared [`google-wif-auth`](https://carrefour-be.gitlab.host/other/technology-and-operations-cloud/one-infra/pipelines/google-wif-auth) include. Plan jobs use the read-only `PLAN_SERVICE_ACCOUNT` (falling back to `SERVICE_ACCOUNT` when it is not set); the manual apply uses the deploy SA `SERVICE_ACCOUNT`, which WIF only allows from the protected default branch.

Control-plane roots (`master-project`, LZ factory root) must set `WIF_POOL_*` and `SERVICE_ACCOUNT` manually until they have an equivalent bootstrap.
