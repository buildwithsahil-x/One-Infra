variable "project_id" {
  type        = string
  description = "GCP project ID for this environment (set by CI from branch name)."
}

variable "region" {
  type        = string
  description = "Default region for resources in this environment."
  default     = "europe-west1"
}

variable "app_name" {
  type        = string
  description = "Application name (FinOps label)."
}

variable "environment" {
  type        = string
  description = "Environment token (FinOps label) — equals the Git branch name."
}
