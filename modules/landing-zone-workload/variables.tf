variable "app_name" {
  type        = string
  description = "Application / free slug used in project IDs and app_name label."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,28}[a-z0-9]$", var.app_name))
    error_message = "app_name must be lowercase alphanumeric/hyphen, 3-30 chars, start with a letter."
  }
}

variable "environments" {
  type        = list(string)
  description = "Environment tokens (dev/test/prod/shared or free text). One GCP project + envs/{token}/ root per entry."

  validation {
    condition = length(var.environments) > 0 && alltrue([
      for e in var.environments : can(regex("^[a-z][a-z0-9-]{0,18}[a-z0-9]$|^[a-z]$", e))
    ])
    error_message = "environments must be non-empty; each token must be project-id safe (lowercase, digits, hyphens)."
  }
}

variable "folder_ids" {
  type        = map(string)
  description = "Parent folder ID per environment (folders/NNN or numeric). Keys must match var.environments exactly so each env project can land in a different folder (e.g. prod vs non-prod)."

  validation {
    condition = alltrue([
      for _, v in var.folder_ids : can(regex("^(folders/[0-9]+|[0-9]+)$", v))
    ])
    error_message = "Each folder_ids value must be folders/<numeric> or a numeric folder id."
  }

  validation {
    condition = (
      length(setsubtract(toset(var.environments), toset(keys(var.folder_ids)))) == 0 &&
      length(setsubtract(toset(keys(var.folder_ids)), toset(var.environments))) == 0
    )
    error_message = "folder_ids keys must match environments exactly (same set of env tokens)."
  }
}

variable "billing_account" {
  type        = string
  description = "Carrefour Belgium GCP billing account (fixed default)."
  default     = "01EEDD-2A6704-136392"
}

variable "human_group_emails" {
  type        = list(string)
  description = "Google Group emails granted roles/viewer on each project."
  default     = []
}

variable "plan_sa_roles" {
  type        = list(string)
  description = "IAM roles granted to the read-only plan service account on each project. Used by plan jobs, also on merge requests. Must stay read-only."
  default = [
    "roles/viewer",
  ]

  validation {
    condition     = length(setintersection(toset(var.plan_sa_roles), toset(["roles/owner", "roles/editor"]))) == 0
    error_message = "plan_sa_roles must be read-only (no roles/owner or roles/editor)."
  }
}

variable "deploy_sa_roles" {
  type        = list(string)
  description = "IAM roles granted to the deploy service account on each project (interim baseline). Never roles/owner."
  default = [
    "roles/editor",
  ]

  validation {
    condition     = !contains(var.deploy_sa_roles, "roles/owner")
    error_message = "deploy_sa_roles must not include roles/owner."
  }
}

variable "project_creator_member" {
  type        = string
  description = "IAM member that creates the projects (e.g. serviceAccount:<landing zone factory SA>). GCP grants it roles/owner on create; the module removes that grant on greenfield projects. Null skips removal."
  default     = null

  validation {
    condition     = var.project_creator_member == null || can(regex("^(serviceAccount|user):[^@]+@[^@]+$", var.project_creator_member))
    error_message = "project_creator_member must be serviceAccount:<email> or user:<email>."
  }
}

variable "budget_amount" {
  type        = number
  description = "Monthly budget amount (currency units) per project."

  validation {
    condition     = var.budget_amount >= 0
    error_message = "budget_amount must be 0 or more."
  }
}

variable "budget_currency_code" {
  type        = string
  description = "Budget currency code."
  default     = "EUR"
}

variable "budget_alert_thresholds" {
  type        = list(number)
  description = "Budget alert threshold percentages (e.g. 0.5 = 50%)."
  default     = [0.5, 0.9, 1.0]
}

variable "finops_notification_channel_id" {
  type        = string
  description = "Full resource name of the central FinOps monitoring notification channel."
}

variable "activate_apis" {
  type        = list(string)
  description = "Project services to enable on each project."
  default = [
    "compute.googleapis.com",
    "iam.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
  ]
}

variable "gitlab_group_id" {
  type        = number
  description = "GitLab group ID where the consumer workload repository is created. Required unless adopted.gitlab_repo_enabled = false."
  default     = null

  validation {
    condition     = (var.adopted != null && !try(var.adopted.gitlab_repo_enabled, false)) || var.gitlab_group_id != null
    error_message = "gitlab_group_id is required when stamping a GitLab workload repository."
  }
}

variable "gitlab_project_name" {
  type        = string
  description = "GitLab project path/name for the workload repo. Required unless adopted.gitlab_repo_enabled = false."
  default     = null

  validation {
    condition     = (var.adopted != null && !try(var.adopted.gitlab_repo_enabled, false)) || (var.gitlab_project_name != null && length(trimspace(coalesce(var.gitlab_project_name, ""))) > 0)
    error_message = "gitlab_project_name is required when stamping a GitLab workload repository."
  }
}

variable "gitlab_project_description" {
  type        = string
  description = "GitLab project description."
  default     = "One Infra consumer landing zone (workload)"
}

variable "pipeline_include_ref" {
  type        = string
  description = "SemVer tag/ref for terraform-workload-pipeline include."
  default     = "v0.4.0"
}

variable "wif_pool_provider" {
  type        = string
  description = "GitLab CI variable WIF_POOL_PROVIDER (STS audience for token exchange). Also used to derive pool project number and pool id for WIF bindings."
  default     = "//iam.googleapis.com/projects/390796987105/locations/global/workloadIdentityPools/gitlab-pool-923ce682/providers/gitlab-provider-923ce682"

  validation {
    condition = can(regex(
      "^//iam\\.googleapis\\.com/projects/[0-9]+/locations/global/workloadIdentityPools/[^/]+/providers/[^/]+$",
      var.wif_pool_provider,
    ))
    error_message = "wif_pool_provider must match //iam.googleapis.com/projects/{project_number}/locations/global/workloadIdentityPools/{pool_id}/providers/{provider_id}."
  }
}

variable "wif_pool_audience" {
  type        = string
  description = "GitLab CI variable WIF_POOL_AUDIENCE (OIDC id_token audience)."
  default     = "https://carrefour-be.gitlab.host"
}

variable "enable_wif_bindings" {
  type        = bool
  description = "When true, grant roles/iam.workloadIdentityUser on each deploy SA for this GitLab project via the shared WIF pool."
  default     = true
}

variable "deploy_approvers" {
  type = map(object({
    usernames = optional(list(string), [])
    groups    = optional(list(string), [])
  }))
  description = <<-EOT
    Deployment approvals per environment (key = env token), checked before the
    manual apply runs. Every user in usernames must approve; for each GitLab
    group (full path) in groups, one approval from any member is needed.
    Environments without an entry need no approval. Approvers must have access
    to the GitLab project.
  EOT
  default     = {}

  validation {
    condition     = length(setsubtract(toset(keys(var.deploy_approvers)), toset(var.environments))) == 0
    error_message = "deploy_approvers keys must be environments of this landing zone."
  }

  validation {
    condition     = alltrue([for _, a in var.deploy_approvers : length(a.usernames) + length(a.groups) > 0])
    error_message = "Each deploy_approvers entry needs at least one username or group."
  }
}

variable "project_deletion_policy" {
  type        = string
  description = "deletion_policy on the GCP projects. PREVENT (default) blocks Terraform from deleting them; set DELETE only for a planned removal or rebuild."
  default     = "PREVENT"

  validation {
    condition     = contains(["PREVENT", "DELETE", "ABANDON"], var.project_deletion_policy)
    error_message = "project_deletion_policy must be PREVENT, DELETE or ABANDON."
  }
}

variable "pipeline_layout" {
  type        = string
  description = "How the stamped repo isolates environments: directories (envs/{env}/) or branches (long-lived Git branches)."
  default     = "directories"

  validation {
    condition     = contains(["directories", "branches"], var.pipeline_layout)
    error_message = "pipeline_layout must be \"directories\" or \"branches\"."
  }
}

variable "gitlab_members" {
  type = object({
    guest            = optional(list(string), [])
    planner          = optional(list(string), [])
    reporter         = optional(list(string), [])
    security_manager = optional(list(string), [])
    developer        = optional(list(string), [])
    maintainer       = optional(list(string), [])
  })
  description = "GitLab usernames to grant direct project membership, keyed by access level (guest, planner, reporter, security_manager, developer, maintainer)."
  default     = {}

  validation {
    condition = (
      length(flatten([
        var.gitlab_members.guest,
        var.gitlab_members.planner,
        var.gitlab_members.reporter,
        var.gitlab_members.security_manager,
        var.gitlab_members.developer,
        var.gitlab_members.maintainer,
        ])) == length(distinct(flatten([
          var.gitlab_members.guest,
          var.gitlab_members.planner,
          var.gitlab_members.reporter,
          var.gitlab_members.security_manager,
          var.gitlab_members.developer,
          var.gitlab_members.maintainer,
      ])))
    )
    error_message = "Each GitLab username may appear under only one role in gitlab_members."
  }
}

variable "adopted" {
  type = object({
    owner = string
    notes = optional(string)
    projects = map(object({
      project_id          = string
      name                = optional(string)
      extra_labels        = optional(map(string), {})
      billing_budget_name = optional(string)
    }))
    gitlab_repo_enabled = optional(bool, false)
  })
  default     = null
  description = "Brownfield adoption configuration for existing GCP projects that pre-date One Infra. Leave null for greenfield landing zones."

  validation {
    condition = (
      var.adopted == null ? true :
      length(setsubtract(toset(var.environments), toset(keys(var.adopted.projects)))) == 0 &&
      length(setsubtract(toset(keys(var.adopted.projects)), toset(var.environments))) == 0
    )
    error_message = "When adopted is set, adopted.projects keys must match var.environments exactly."
  }

  validation {
    condition = (
      var.adopted == null ? true :
      alltrue([
        for _, p in var.adopted.projects :
        can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", p.project_id))
      ])
    )
    error_message = "Each adopted.projects[*].project_id must be a valid 6-30 character GCP project ID."
  }

  validation {
    condition     = var.adopted == null ? true : length(trimspace(var.adopted.owner)) > 0
    error_message = "adopted.owner must be non-empty."
  }
}
