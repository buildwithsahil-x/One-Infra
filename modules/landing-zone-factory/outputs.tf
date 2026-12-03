output "factory_service_account_email" {
  description = "Factory CI service account email (hosted in the master project). Bind via WIF; Security grants org/folder roles."
  value       = google_service_account.factory.email
}

output "plan_service_account_email" {
  description = "Read-only plan service account email (hosted in the master project). Security grants read-only org/folder roles."
  value       = google_service_account.plan.email
}

output "factory_service_account_id" {
  description = "GCP account_id of the factory CI service account."
  value       = google_service_account.factory.account_id
}

output "master_project_id" {
  description = "Master GCP project hosting the factory CI service account."
  value       = var.master_project_id
}

output "gitlab_project_id" {
  description = "Numeric GitLab project ID."
  value       = gitlab_project.factory.id
}

output "gitlab_project_path" {
  description = "GitLab project path_with_namespace."
  value       = gitlab_project.factory.path_with_namespace
}

output "gitlab_project_web_url" {
  description = "GitLab project web URL."
  value       = gitlab_project.factory.web_url
}

output "gitlab_members" {
  description = "Map of GitLab username => access_level granted on the stamped project."
  value       = local.gitlab_members_by_username
}

output "wif_binding_checklist" {
  description = "Post-apply checklist for WIF and CI."
  value = {
    gitlab_project       = gitlab_project.factory.path_with_namespace
    service_account      = google_service_account.factory.email
    master_project       = var.master_project_id
    plan_service_account = google_service_account.plan.email
    wif_binding = var.enable_wif_bindings ? {
      deploy = google_service_account_iam_member.gitlab_wif[0].member
      plan   = google_service_account_iam_member.plan_wif[0].member
    } : null
    ci_variables = ["SERVICE_ACCOUNT (protected)", "PLAN_SERVICE_ACCOUNT", "WIF_POOL_PROVIDER", "WIF_POOL_AUDIENCE"]
    steps = var.enable_wif_bindings ? [
      "Ask Security to grant org/folder roles this factory needs on the factory SA, and the read-only equivalents on the plan SA.",
      "WIF: the plan SA is usable by any pipeline of this GitLab project; the factory SA only from the protected default branch.",
      "Pin terraform-factory-pipeline v0.4.0 or later in the factory repo so plan jobs use PLAN_SERVICE_ACCOUNT.",
      "Verify a merge request plan and an apply on the default branch.",
      ] : [
      "WIF bindings skipped (enable_wif_bindings = false). Bind manually if needed.",
      "Ask Security to grant org/folder roles on the factory SA and read-only roles on the plan SA.",
    ]
  }
}
