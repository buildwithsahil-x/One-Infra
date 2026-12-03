variable "factory_name" {
  type        = string
  description = "Factory slug used in SA account_id (sa-one-infra-<factory_name>-fty). Keep short (GCP account_id max 30)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,12}$", var.factory_name)) && length("sa-one-infra-${var.factory_name}-fty") <= 30
    error_message = "factory_name must be lowercase alphanumeric/hyphen, start with a letter, and fit sa-one-infra-<name>-fty (≤30 chars total; name ≤13)."
  }
}

variable "master_project_id" {
  type        = string
  description = "Master GCP project that hosts the factory CI service account."
  default     = "pj-becfr-v1-one-infra-master"
}

variable "gitlab_group_id" {
  type        = number
  description = "GitLab group ID for the factory repository (typically One Infra factories subgroup)."
}

variable "gitlab_project_name" {
  type        = string
  description = "GitLab project path/name for the factory repo."
}

variable "gitlab_project_description" {
  type        = string
  description = "GitLab project description."
  default     = "One Infra IT Cloud factory landing zone"
}

variable "pipeline_include_ref" {
  type        = string
  description = "SemVer tag/ref for terraform-factory-pipeline include. State groups need v0.5.0 or later."
  default     = "v0.5.3"
}

variable "state_groups" {
  type = map(object({
    deploy_approvers = optional(object({
      usernames = optional(list(string), [])
      groups    = optional(list(string), [])
    }), {})
  }))
  description = <<-EOT
    State groups of the factory repository (key = group directory). Each group
    gets its own Terraform root, and every <group>/<id>.tfvars is one target
    with GitLab state <group>-<id>. Empty = single root with state default.
    deploy_approvers protects the group's GitLab environment: every user in
    usernames must approve, and for each GitLab group (full path) in groups one
    approval from any member is needed. Approvers must have access to the
    GitLab project. Skeleton is bootstrap-only: set this before the first stamp.
  EOT
  default     = {}

  validation {
    condition = alltrue([
      for g in keys(var.state_groups) : can(regex("^[a-z][a-z0-9_-]*$", g)) && !contains(["modules", "ci"], g)
    ])
    error_message = "State group names must be lowercase directory names (letters, digits, '_', '-'), starting with a letter, and not \"modules\" or \"ci\"."
  }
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
  description = "When true, grant roles/iam.workloadIdentityUser on the factory CI SA for this GitLab project via the shared WIF pool."
  default     = true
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
