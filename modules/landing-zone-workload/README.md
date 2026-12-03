# Landing Zone: Workload (consumer)

Choose isolation model at creation with `pipeline_layout`:

| Value | Repo shape | CI include |
|-------|------------|------------|
| `directories` (default) | `envs/{env}/` roots | `terraform-workload-pipeline.yml` (per env) |
| `branches` | Single root + Git branches per env | `terraform-workload-branch-pipeline.yml` |

Both support any `environments` list (known tokens or free text).

At bootstrap the module also:

- Creates one project per environment, `pj-becfr-<app_name>-<env>`, without the default VPC (`auto_create_network = false`); connectivity comes from Networking. `deletion_policy` defaults to `PREVENT` (`project_deletion_policy`)
- Labels each project `app_name` and `env`
- Removes the automatic `roles/owner` grant of the stamping identity when `project_creator_member` is set (greenfield projects only)

- Creates two service accounts per environment project: `sa-tf-plan` (read-only, `plan_sa_roles`) and `sa-tf-deploy` (`deploy_sa_roles`)
- Sets GitLab CI variables `PLAN_SERVICE_ACCOUNT_<ENV>`, `SERVICE_ACCOUNT_<ENV>` (protected) and `WIF_POOL_*`
- Creates WIF bindings (`roles/iam.workloadIdentityUser`, shared pool; disable with `enable_wif_bindings = false`):
  - plan SA: any pipeline of the stamped GitLab project (`attribute.repository`)
  - deploy SA: only the protected ref that applies the env (`subject/<gitlab project id>::<ref>`; default branch, or the env branch for `branches`)
- Protects the default branch (and env branches) for Maintainers, protects all tags, and creates a protected GitLab environment per env: only Maintainers deploy, with optional approvals per env (`deploy_approvers`)

Skeleton file ownership:

- **Platform-managed** (`.gitlab-ci.yml`, `backend.tf`): kept in sync with the module on every apply, so pipeline ref bumps reach existing repos. Do not edit these in the workload repo. Roll out pipeline changes per landing zone via `pipeline_include_ref`.
- **Seeded once** (`main.tf`, `variables.tf`, `providers.tf`, `versions.tf`, `*.tfvars`, `README.md`): created at bootstrap, then owned by the workload team (for example to add providers to `versions.tf`). Re-stamping never overwrites them. Template changes to these files only reach new landing zones.

Workload teams can add any other `.tf` files next to these.

## Adopting existing GCP projects (`adopted`)

For brownfield GCP projects that pre-date One Infra, pass `adopted`:

```hcl
adopted = {
  owner               = "ecommerce-team@carrefour.com"
  notes               = "Imported from legacy estate"
  gitlab_repo_enabled = false
  projects = {
    dev = {
      project_id   = "pj-becfr-v1-onesite-dev"
      name         = "pj-becfr-v1-onesite-dev"
      extra_labels = { cost_center = "cc-102" }
    }
    prod = {
      project_id = "pj-becfr-v1-onesite-prod"
    }
  }
}
```

When `adopted` is set:
- `projects[env].project_id` and `name` override the computed `pj-becfr-<app_name>-<env>` naming convention.
- `projects[env].extra_labels` are merged with `{ app_name, env }` so existing labels are not removed on import.
- `google_project_iam_member_remove.creator_owner` is skipped.
- When `gitlab_repo_enabled = false` (default for adopted projects), the module manages the GCP projects, baseline APIs, FinOps budgets and Viewer group bindings without creating a GitLab workload repository or `sa-tf-deploy` / `sa-tf-plan` until the team is ready (`gitlab_repo_enabled = true`).
- `check "adopted_noncompliant"` and `output "noncompliant"` report every active deviation from greenfield standards.

## Who can deploy

Merge request pipelines plan with the read-only plan SA. Only the manual apply
on the protected branch can impersonate the deploy SA, so changing
`.gitlab-ci.yml` in a merge request cannot deploy. The apply job runs in the
protected GitLab environment `<env>`; add approvals per environment:

```hcl
deploy_approvers = {
  prod = {
    usernames = ["alice"]              # every listed user must approve
    groups    = ["my-group/team-leads"] # one approval from any member of each group
  }
}
```

WIF relies on the shared GitLab provider mapping `google.subject = <project_id>::<ref>` and `attribute.repository = <project_path>`. See the `wif_binding_checklist` output.

## Removing a workload landing zone

Removing the module call requires `project_deletion_policy = "DELETE"` to be applied first (the default `PREVENT` blocks project deletion). Removing the landing zone then deletes the GCP projects, service accounts, WIF bindings, budgets and managed GitLab settings, and archives the GitLab project instead of deleting it (`archive_on_destroy = true`).

## GitLab members

Optional `gitlab_members` grants direct project membership by GitLab username:

```hcl
gitlab_members = {
  developer  = ["alice", "bob"]
  maintainer = ["carol"]
  # guest / planner / reporter / security_manager also supported
}
```
