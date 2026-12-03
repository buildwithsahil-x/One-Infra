variable "target_id" {
  type        = string
  description = "Factory landing zone key (set by CI from factories/<target_id>.tfvars)."
}

variable "factory_name" {
  type        = string
  description = "Short factory identifier used in the service account names (sa-one-infra-<factory_name>-fty and -pln)."
}

variable "gitlab_group_id" {
  type        = number
  description = "Numeric GitLab group ID where the factory repository is created."
}

variable "gitlab_project_name" {
  type        = string
  description = "Name of the GitLab factory repository in gitlab_group_id."
}

variable "master_project_id" {
  type        = string
  description = "GCP master project ID where the factory deploy and plan service accounts live."
  default     = "pj-becfr-v1-one-infra-master"
}

variable "gitlab_project_description" {
  type        = string
  description = "Description of the stamped GitLab factory repository."
  default     = "One Infra IT Cloud factory landing zone"
}

variable "pipeline_include_ref" {
  type        = string
  description = "SemVer tag of terraform-factory-pipeline used when bootstrapping a new factory repository."
  default     = "v0.5.3"
}

variable "state_groups" {
  type = map(object({
    deploy_approvers = optional(object({
      usernames = optional(list(string), [])
      groups    = optional(list(string), [])
    }), {})
  }))
  description = "State groups for this factory (empty = single root). Skeleton content is bootstrap-only; day-2 repo edits belong to the factory repo."
  default     = {}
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
