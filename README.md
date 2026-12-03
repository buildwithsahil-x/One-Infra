# Landing Zone Factory

IT Cloud factory that stamps **both**:

- **Consumer landing zones** (`workloads/<app_name>.tfvars`, state `workloads-<app_name>`) -> `modules/landing-zone-workload` (creates GCP projects and workload GitLab repository)
- **Factory landing zones** (`factories/<factory_key>.tfvars`, state `factories-<factory_key>`) -> `modules/landing-zone-factory` (GitLab + CI SAs in master; **no** house GCP project)

Billing account (`01EEDD-2A6704-136392`) and the central FinOps notification channel (`finops_notification_channel_id`) are fixed at the `workloads/` root level for all consumer LZs.
Networking is out of scope (Networking team repos).

## State groups

| Group directory | File pattern | GitLab state & job prefix | Target ID (`var.target_id`) |
|-----------------|--------------|---------------------------|-----------------------------|
| `workloads/` | `workloads/<app_name>.tfvars` | `workloads-<app_name>` | `<app_name>` |
| `factories/` | `factories/<factory_key>.tfvars` | `factories-<factory_key>` | `<factory_key>` |

Changing a single `.tfvars` file in a merge request only plans and applies that state.

## Add a consumer Landing Zone (`workloads/<app_name>.tfvars`)

Create `workloads/<app_name>.tfvars` (for example `workloads/dataplat.tfvars`):

```hcl
app_name            = "dataplat"
gitlab_group_id     = 12345
gitlab_project_name = "data-platform-infra"
environments        = ["dev", "test", "prod"]
folder_ids = {
  dev  = "folders/123"
  test = "folders/123"
  prod = "folders/456"
}
human_group_emails   = ["data-team@carrefour.com"]
budget_amount        = 500
pipeline_include_ref = "v0.4.0" # required, see below

# Optional: approvals before the manual apply to an environment.
# Every listed user must approve; one approval per listed GitLab group.
deploy_approvers = {
  prod = { usernames = ["alice"], groups = ["data-platform/leads"] }
}
```

Projects are named `pj-becfr-<app_name>-<env>`. Each environment gets a read-only plan SA (`sa-tf-plan`) and a deploy SA (`sa-tf-deploy`); only the protected branch that applies an environment can use its deploy SA.

`pipeline_include_ref` is required when stamping a GitLab workload repository and pins the workload pipeline per landing zone. The factory keeps the repository's `.gitlab-ci.yml` and `backend.tf` in sync with the module on every apply, so a landing zone only moves to another pipeline version through a change to its own file, never through a default. New landing zones get the latest released tag (the `create_landing_zone` constant in the request schema).

## Adopt existing GCP projects (`workloads/<app_name>.tfvars`)

Existing GCP projects that pre-date One Infra can be imported into a workload landing zone state by setting `adopted`:

```hcl
app_name     = "onesite"
environments = ["dev", "prod"]
folder_ids = {
  dev  = "folders/123"
  prod = "folders/456"
}
human_group_emails = ["ecommerce-team@carrefour.com"]
budget_amount      = 100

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

`workloads/main.tf` generates config-driven `import` blocks for `adopted.projects` automatically, so adding `workloads/<app_name>.tfvars` imports the projects during the merge request plan and applies the baseline in a single pass.

## Add a factory landing zone (`factories/<factory_key>.tfvars`)

No GCP project, no environments list. Creates a GitLab repo and two SAs in the master project: `sa-one-infra-<factory_name>-fty` (deploy, protected default branch only) and `sa-one-infra-<factory_name>-pln` (read-only plan). Security grants roles to both.

- No `state_groups` (default): one root, state `default` (folder-scoped factories, sandboxes)
- `state_groups = { projects = {} }`: a `projects/` root and one GitLab state per `projects/<gcp_project_id>.tfvars` (product factories). Each group gets a protected GitLab environment; optional `deploy_approvers` per group
- Skeleton content is bootstrap-only. After the first stamp, the factory team updates the pipeline and repo files itself; the LZ factory does not refresh them

Create `factories/<factory_key>.tfvars` (for example `factories/cloud-sql.tfvars`):

```hcl
factory_name        = "cloudsql"
gitlab_group_id     = 12345 # One Infra factories group
gitlab_project_name = "cloud-sql-factory"
state_groups        = { projects = {} }
```

## Variable reference

### Consumer landing zones (`workloads/<app_name>.tfvars`)

#### Core and GitLab repository

| Variable | Required / Default | Expected format / values | Use case | Impact |
|----------|--------------------|--------------------------|----------|--------|
| `app_name` | Optional (default: file stem `target_id`) | Lowercase letters, digits, hyphens; 3 to 30 chars; starts with a letter (`^[a-z][a-z0-9-]{1,28}[a-z0-9]$`). If set, must match `<app_name>` in `workloads/<app_name>.tfvars`. | Identifies the application in project IDs (`pj-becfr-<app_name>-<env>`) and the `app_name` GCP label. | Greenfield: full project ID `pj-becfr-<app_name>-<env>` must be 30 chars or fewer; changing `app_name` forces project replacement (blocked by `PREVENT`). Adopted: updates the `app_name` label in place. |
| `environments` | Required | Non-empty `list(string)` of lowercase project-ID-safe tokens (`^[a-z][a-z0-9-]{0,18}[a-z0-9]$` or single letter), e.g. `["dev", "test", "prod"]`. | Declares the environments belonging to the landing zone. | Creates one GCP project, billing budget, plan SA, deploy SA, and protected GitLab environment per entry (plus `envs/<env>/` files or an `<env>` branch when the GitLab repo is enabled). Removing an entry attempts to destroy its GCP project (blocked unless `project_deletion_policy` is `DELETE` or `ABANDON`). |
| `folder_ids` | Required | `map(string)` keyed by every token in `environments`. Values must be `folders/<numeric>` or `<numeric>`. | Places each environment project in its target GCP folder (for example separating non-prod and prod folders). | Sets the parent folder of each `google_project`. Changing a folder ID moves the existing GCP project to the new folder in place. |
| `gitlab_group_id` | Conditional (required unless `adopted.gitlab_repo_enabled = false`, default: `null`) | Numeric GitLab group ID, e.g. `1970`. | Selects the GitLab group where the consumer workload repository is created. | Sets `namespace_id` on `gitlab_project`. Omitted when adopting projects without a GitLab workload repo. |
| `gitlab_project_name` | Conditional (required unless `adopted.gitlab_repo_enabled = false`, default: `null`) | Non-empty GitLab repository name / path slug, e.g. `"data-platform-infra"`. | Names the stamped GitLab workload repository inside `gitlab_group_id`. | Sets both `name` and `path` on `gitlab_project`. Removing the landing zone archives the repository (`archive_on_destroy = true`) rather than deleting it. |
| `gitlab_project_description` | Optional (default: `"One Infra consumer landing zone (workload)"`) | Free-text `string`. | Gives the GitLab repository a team-specific description. | Updates the GitLab project description in place. Ignored when `adopted.gitlab_repo_enabled = false`. |
| `pipeline_include_ref` | Conditional (required unless `adopted.gitlab_repo_enabled = false`, default: `null`) | Released SemVer tag (`vX.Y.Z`) of `terraform-workload-pipeline`, e.g. `"v0.4.0"`. | Pins the workload CI pipeline version per landing zone so upgrades happen explicitly per `.tfvars` file. | Reconciled on every apply: changing this tag commits an updated `.gitlab-ci.yml` to `main` in the workload repo. Other starter files (`main.tf`, `variables.tf`, `providers.tf`, `versions.tf`, `README.md`) are bootstrap-only and are never overwritten. |
| `pipeline_layout` | Optional (default: `"directories"`) | `"directories"` or `"branches"`. | Chooses how the workload repo isolates environments: `envs/<env>/` directories deployed from protected `main`, or long-lived protected Git branches named after each environment with `<env>.tfvars` at the repo root. | Controls generated skeleton files, protected branches, WIF deploy SA subject bindings (default branch vs per-env branch), and the `APP_NAME` CI variable (`branches` only). Choose before the first stamp; changing it later alters WIF subjects and repo structure. |

#### Access, approvals and IAM

| Variable | Required / Default | Expected format / values | Use case | Impact |
|----------|--------------------|--------------------------|----------|--------|
| `human_group_emails` | Optional (default: `[]`) | `list(string)` of Google Group emails, e.g. `["data-team@carrefour.com"]`. | Grants the application team read-only console and API visibility on all environment projects. | Adds `roles/viewer` (`google_project_iam_member`) for each listed group on every environment project. Leave empty to skip human viewer bindings. |
| `deploy_sa_roles` | Optional (default: `["roles/editor"]`) | `list(string)` of GCP IAM roles. Must **not** include `roles/owner`. | Customizes project-level permissions for each environment's `sa-tf-deploy` CI service account. | Grants every listed role to `sa-tf-deploy` on each environment project (only used by protected deploy branches via WIF). Ignored when `adopted.gitlab_repo_enabled = false`. |
| `plan_sa_roles` | Optional (default: `["roles/viewer"]`) | `list(string)` of read-only GCP IAM roles. Must **not** include `roles/owner` or `roles/editor`. | Grants extra read-only roles if `terraform plan` needs to inspect resources not covered by `roles/viewer` (for example Secret Manager metadata). | Grants every listed role to `sa-tf-plan` on each environment project. Because `sa-tf-plan` is usable from merge request pipelines, keep these roles strictly read-only. Ignored when `adopted.gitlab_repo_enabled = false`. |
| `deploy_approvers` | Optional (default: `{}`) | `map(object({ usernames = optional(list(string), []), groups = optional(list(string), []) }))` keyed by environment tokens in `environments`. Each entry must specify at least one username or group. | Requires human approval in GitLab before the manual `apply` job can run on sensitive environments (typically `prod`). | Configures approval rules on the environment's GitLab protected environment. Every listed user must approve, and each listed GitLab group (full path, e.g. `"data-platform/leads"`) requires one approval from any member. Approvers must have access to the GitLab project. Environments without an entry need no approval (Maintainers can run apply directly). |
| `gitlab_members` | Optional (default: `{}`) | Object with optional lists of GitLab usernames per role: `guest`, `planner`, `reporter`, `security_manager`, `developer`, `maintainer`. Each username may appear under only one role. | Grants direct membership on the stamped GitLab repository to users who do not already inherit sufficient access from the parent GitLab group. | Manages `gitlab_project_membership` resources. Only list users whose inherited group role is lower than the requested role (GitLab returns HTTP 400 if a user already inherits an equal or higher role from the parent group). Ignored when `adopted.gitlab_repo_enabled = false`. |

#### FinOps, APIs and lifecycle

| Variable | Required / Default | Expected format / values | Use case | Impact |
|----------|--------------------|--------------------------|----------|--------|
| `budget_amount` | Required | `number` >= `0` (floored to whole currency units). | Sets the monthly FinOps spend budget per environment project. | Creates or updates one `google_billing_budget` per environment project, alerting the central FinOps notification channel (default IAM email recipients are disabled). |
| `budget_currency_code` | Optional (default: `"EUR"`) | ISO 4217 currency code `string`, e.g. `"EUR"`. | Overrides the budget currency if a billing account or project requires a currency other than EUR. | Sets `specified_amount.currency_code` on each environment's billing budget. |
| `budget_alert_thresholds` | Optional (default: `[0.5, 0.9, 1.0]`) | `list(number)` of spend fractions (`0.5` = 50%, `1.0` = 100%). | Adjusts when FinOps budget alerts fire (for example adding an `0.8` or `1.2` threshold). | Configures `threshold_rules` (based on `CURRENT_SPEND`) on every environment's billing budget. |
| `activate_apis` | Optional (default: 8 baseline APIs: `compute`, `iam`, `cloudresourcemanager`, `serviceusage`, `logging`, `monitoring`, `sqladmin`, `secretmanager` `.googleapis.com`) | `list(string)` of GCP service names (`<service>.googleapis.com`). | Ensures required baseline GCP APIs are enabled on every environment project before workloads deploy. | Enables each listed API via `google_project_service` with `disable_on_destroy = false`. Removing an API from this list stops Terraform from managing it without disabling the API in GCP. |
| `project_deletion_policy` | Optional (default: `"PREVENT"`) | `"PREVENT"`, `"DELETE"`, or `"ABANDON"`. | Safeguards GCP projects against accidental destruction, or temporarily allows planned decommissioning or state detachment. | `PREVENT` blocks Terraform from destroying any project. `DELETE` allows Terraform to delete the GCP project when an environment or landing zone is removed. `ABANDON` removes the project from Terraform state while leaving it intact in GCP. |

#### Brownfield adoption (`adopted`)

Leave `adopted` unset (`null`, default) for new greenfield landing zones. Set `adopted` to import pre-existing GCP projects into state without recreating them.

| Field | Required / Default | Expected format / values | Use case | Impact |
|-------|--------------------|--------------------------|----------|--------|
| `adopted.owner` | Required when `adopted` is set | Non-empty `string` (team email or owner name). | Tracks who owns the legacy estate and any non-compliant settings. | Recorded in Terraform `check "adopted_noncompliant"` output when legacy settings diverge from One Infra standards. |
| `adopted.notes` | Optional (default: `null`) | Free-text `string`. | Documents adoption context or migration notes alongside the configuration. | Informational only; no infrastructure effect. |
| `adopted.gitlab_repo_enabled` | Optional (default: `false`) | `bool` (`true` or `false`). | Controls phased adoption: import and baseline GCP projects first (`false`), then stamp the GitLab workload repo and CI SAs later (`true`). | When `false`, skips creating the GitLab repo, `sa-tf-deploy`, `sa-tf-plan`, and WIF bindings, and allows omitting `gitlab_group_id`, `gitlab_project_name`, and `pipeline_include_ref`. Emits a non-blocking compliance check warning until enabled. |
| `adopted.projects.<env>.project_id` | Required per env when `adopted` is set | Valid 6 to 30 char GCP project ID (`^[a-z][a-z0-9-]{4,28}[a-z0-9]$`). Map keys must match `environments` exactly. | Maps each environment token to an existing GCP project ID that may not follow `pj-becfr-<app_name>-<env>`. | Generates a config-driven `import` block for `google_project.env[<env>]` so Terraform imports the project automatically on the first apply. Emits a non-blocking check warning if the ID does not match the standard naming convention. |
| `adopted.projects.<env>.name` | Optional (default: `project_id`) | `string` (existing GCP project display name). | Preserves a legacy GCP project display name that differs from `project_id`. | Sets `google_project.name`. If omitted, Terraform renames the project display name to `project_id`. Emits a non-blocking check warning if `name` differs from `project_id`. |
| `adopted.projects.<env>.extra_labels` | Optional (default: `{}`) | `map(string)` of existing GCP project labels. | Preserves legacy labels (such as `cost_center`) so Terraform does not strip them on import. | Merged underneath the standard `app_name` and `env` labels on `google_project.labels`. Emits a non-blocking check warning while non-standard labels remain. |
| `adopted.projects.<env>.billing_budget_name` | Optional (default: `null`) | Full GCP billing budget resource name (`billingAccounts/<account_id>/budgets/<budget_id>`). | Imports an existing billing budget instead of creating a duplicate one. | Generates a config-driven `import` block for `google_billing_budget.env[<env>]` and reconciles its amount, thresholds, and FinOps notification channel. |

> [!NOTE]
> For adopted projects, the automatic removal of the project creator's `roles/owner` grant is skipped (since the landing zone factory did not create them).

#### Platform-managed and CI-injected variables (`workloads/`)

Do not set these in `workloads/<app_name>.tfvars` unless explicitly needed:

| Variable | Default / Source | Purpose |
|----------|------------------|---------|
| `target_id` | Injected by CI (`-var=target_id=<app_name>`) | Matches the `.tfvars` filename stem and scopes the GitLab state (`workloads-<app_name>`). |
| `billing_account` | `"01EEDD-2A6704-136392"` | Fixed Carrefour Belgium GCP billing account attached to every consumer project. |
| `lz_factory_service_account` | `"sa-one-infra-lz-fty@pj-becfr-v1-one-infra-master.iam.gserviceaccount.com"` | Identity that creates greenfield projects; its automatic `roles/owner` grant is removed once baseline IAM is applied. |
| `finops_notification_channel_id` | `"projects/pj-becfr-v1-one-infra-master/notificationChannels/8115694854107147154"` | Central FinOps monitoring notification channel attached to every consumer billing budget. |

---

### Factory landing zones (`factories/<factory_key>.tfvars`)

| Variable | Required / Default | Expected format / values | Use case | Impact |
|----------|--------------------|--------------------------|----------|--------|
| `factory_name` | Required | Lowercase letters, digits, hyphens; starts with a letter; max 13 chars (`^[a-z][a-z0-9-]{0,12}$`). | Short slug used to name the factory's two CI service accounts in the master project: `sa-one-infra-<factory_name>-fty` (deploy) and `sa-one-infra-<factory_name>-pln` (read-only plan), fitting GCP's 30-char limit. | Changing `factory_name` forces replacement of both service accounts, which breaks existing Security org/folder IAM grants and WIF bindings. |
| `gitlab_group_id` | Required | Numeric GitLab group ID, e.g. `1922` (`other/technology-and-operations-cloud/one-infra/factories`). | Selects the GitLab group where the factory repository is created. | Sets `namespace_id` on `gitlab_project`. |
| `gitlab_project_name` | Required | GitLab repository name / path slug, e.g. `"cloud-sql-factory"`. | Names the stamped GitLab factory repository. | Sets both `name` and `path` on `gitlab_project`. Removing the factory archives the repository (`archive_on_destroy = true`) rather than deleting it. |
| `gitlab_project_description` | Optional (default: `"One Infra IT Cloud factory landing zone"`) | Free-text `string`. | Describes what the factory provisions in GitLab. | Updates the GitLab project description in place. |
| `pipeline_include_ref` | Optional (default: `"v0.5.3"`) | Released SemVer tag of `terraform-factory-pipeline`. Must be `v0.5.0` or later when `state_groups` is non-empty. | Pins the factory CI pipeline version written into `.gitlab-ci.yml` at initial bootstrap. | **Bootstrap-only**: factory skeleton files ignore content changes after creation. Changing this variable later in `.tfvars` does not update an existing factory repo; the factory team updates `.gitlab-ci.yml` directly in its own repo. |
| `state_groups` | Optional (default: `{}`) | `map(object({ deploy_approvers = optional(object({ usernames = optional(list(string), []), groups = optional(list(string), []) }), {}) }))`. Keys must be lowercase directory names (`^[a-z][a-z0-9_-]*$`) and cannot be `"modules"` or `"ci"`. | Splits a product factory into isolated state groups (one `<group>/` root and one GitLab state `<group>-<id>` per `<group>/<id>.tfvars`), with optional per-group deployment approvals. Leave empty `{}` for a single-root factory with state `default`. | When non-empty: creates `<group>/` bootstrap skeleton files, sets `ci_forward_deployment_enabled = false` on the GitLab project, and creates a protected GitLab environment per group with optional `deploy_approvers` (every listed username must approve; one member per listed GitLab group full path; approvers must have project access). Updating `deploy_approvers` reconciles the protected environment rules in place. Adding a new group to an already-stamped repo whose files already exist in GitLab requires `import` blocks for those files. |
| `gitlab_members` | Optional (default: `{}`) | Object with optional lists of GitLab usernames per role: `guest`, `planner`, `reporter`, `security_manager`, `developer`, `maintainer`. Each username may appear under only one role. | Grants direct membership on the factory GitLab repository to users who do not already inherit sufficient access from the parent group. | Manages `gitlab_project_membership` resources. Only list users whose inherited group role is lower than the requested role (GitLab returns HTTP 400 otherwise). |

#### Platform-managed and CI-injected variables (`factories/`)

| Variable | Default / Source | Purpose |
|----------|------------------|---------|
| `target_id` | Injected by CI (`-var=target_id=<factory_key>`) | Matches the `.tfvars` filename stem and scopes the GitLab state (`factories-<factory_key>`). |
| `master_project_id` | `"pj-becfr-v1-one-infra-master"` | GCP master project hosting the factory's deploy and plan service accounts. |

## Module source

Until the GitLab Terraform Module Registry is enabled for this group, sources use git `ref`. After registry is live, switch to registry source and SemVer.

## Operator follow-ups

- After stamping a factory LZ: Security org/folder roles on its SA + WIF to its GitLab project
- Consumer LZs: WIF per-env deploy and plan SAs are created automatically by the module
- CI variables on this repo: `WIF_POOL_PROVIDER`, `WIF_POOL_AUDIENCE`, `PLAN_SERVICE_ACCOUNT`, `SERVICE_ACCOUNT` (protected), `GITLAB_PLAN_TOKEN`, `GITLAB_TOKEN` (protected)
