variable "target_id" {
  type        = string
  description = "Consumer landing zone key (set by CI from workloads/<target_id>.tfvars)."
}

variable "app_name" {
  type        = string
  description = "Short application name used in project IDs (pj-becfr-<app_name>-<env>) and the app_name label. Defaults to target_id when omitted."
  default     = null

  validation {
    condition     = var.app_name == null || var.app_name == var.target_id
    error_message = "When app_name is set in workloads/<target_id>.tfvars, it must match the file stem (target_id)."
  }
}

variable "billing_account" {
  type        = string
  description = "Carrefour Belgium GCP billing account (fixed for consumer landing zones)."
  default     = "01EEDD-2A6704-136392"
}

variable "lz_factory_service_account" {
  type        = string
  description = "Email of the identity that applies this root and creates consumer projects. Its automatic roles/owner grant is removed from each greenfield project."
  default     = "sa-one-infra-lz-fty@pj-becfr-v1-one-infra-master.iam.gserviceaccount.com"
}

variable "finops_notification_channel_id" {
  type        = string
  description = "Central FinOps notification channel in the master project, attached to every consumer landing zone budget."
  default     = "projects/pj-becfr-v1-one-infra-master/notificationChannels/8115694854107147154"
}

variable "gitlab_group_id" {
  type        = number
  description = "Numeric GitLab group ID where the workload repository is created. Required unless adopted.gitlab_repo_enabled = false."
  default     = null

  validation {
    condition     = (var.adopted != null && !try(var.adopted.gitlab_repo_enabled, false)) || var.gitlab_group_id != null
    error_message = "gitlab_group_id is required when stamping a GitLab workload repository."
  }
}

variable "gitlab_project_name" {
  type        = string
  description = "Name of the GitLab workload repository in gitlab_group_id. Required unless adopted.gitlab_repo_enabled = false."
  default     = null

  validation {
    condition     = (var.adopted != null && !try(var.adopted.gitlab_repo_enabled, false)) || try(length(trimspace(var.gitlab_project_name)) > 0, false)
    error_message = "gitlab_project_name is required when stamping a GitLab workload repository."
  }
}

variable "environments" {
  type        = list(string)
  description = "Ordered environment tokens for this landing zone (for example [\"dev\", \"test\", \"prod\"])."
}

variable "folder_ids" {
  type        = map(string)
  description = "GCP folder IDs (folders/<number>) keyed by environment token."
}

variable "human_group_emails" {
  type        = list(string)
  description = "Google Group emails granted roles/viewer on each environment project."
  default     = []
}

variable "deploy_sa_roles" {
  type        = list(string)
  description = "Project IAM roles granted to each environment's sa-tf-deploy service account."
  default     = ["roles/editor"]
}

variable "plan_sa_roles" {
  type        = list(string)
  description = "Project IAM roles granted to each environment's sa-tf-plan service account."
  default     = ["roles/viewer"]
}

variable "budget_amount" {
  type        = number
  description = "Monthly budget amount per environment project."
}

variable "budget_currency_code" {
  type        = string
  description = "ISO 4217 currency code for the monthly budget."
  default     = "EUR"
}

variable "budget_alert_thresholds" {
  type        = list(number)
  description = "Budget threshold fractions (for example [0.5, 0.9, 1.0])."
  default     = [0.5, 0.9, 1.0]
}

variable "activate_apis" {
  type        = list(string)
  description = "Baseline GCP APIs enabled on every environment project."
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

variable "gitlab_project_description" {
  type        = string
  description = "Description of the stamped GitLab workload repository."
  default     = "One Infra consumer landing zone (workload)"
}

variable "pipeline_include_ref" {
  type        = string
  description = "Released SemVer tag (vX.Y.Z) of terraform-workload-pipeline pinned for this landing zone. Required unless adopted.gitlab_repo_enabled = false."
  default     = null

  validation {
    condition = (
      (var.adopted != null && !try(var.adopted.gitlab_repo_enabled, false) && var.pipeline_include_ref == null) ||
      try(can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.pipeline_include_ref)), false)
    )
    error_message = "pipeline_include_ref must be a released tag (vX.Y.Z) of terraform-workload-pipeline when stamping a GitLab workload repository."
  }
}

variable "pipeline_layout" {
  type        = string
  description = "Workload repository layout: directories (default) or branches."
  default     = "directories"
}

variable "deploy_approvers" {
  type = map(object({
    usernames = optional(list(string), [])
    groups    = optional(list(string), [])
  }))
  description = "Optional deploy approvers per environment (usernames and/or GitLab group full paths)."
  default     = {}
}

variable "project_deletion_policy" {
  type        = string
  description = "Deletion policy on each google_project (PREVENT or DELETE)."
  default     = "PREVENT"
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
  description = "Direct GitLab project members by role (usernames)."
  default     = {}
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
  description = "Brownfield adoption configuration for existing GCP projects that pre-date One Infra. Leave null for new landing zones."
}
