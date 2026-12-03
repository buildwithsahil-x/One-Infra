output "project_ids" {
  description = "Map of environment => GCP project ID."
  value       = { for k, p in google_project.env : k => p.project_id }
}

output "project_numbers" {
  description = "Map of environment => GCP project number."
  value       = { for k, p in google_project.env : k => p.number }
}

output "deploy_service_account_emails" {
  description = "Map of environment => deploy service account email. Bind each to the GitLab project via WIF."
  value       = { for k, sa in google_service_account.deploy : k => sa.email }
}

output "gitlab_project_id" {
  description = "Numeric GitLab project ID (null when adopted.gitlab_repo_enabled = false)."
  value       = try(gitlab_project.workload[0].id, null)
}

output "gitlab_project_path" {
  description = "GitLab project path_with_namespace (null when adopted.gitlab_repo_enabled = false)."
  value       = try(gitlab_project.workload[0].path_with_namespace, null)
}

output "gitlab_project_web_url" {
  description = "GitLab project web URL (null when adopted.gitlab_repo_enabled = false)."
  value       = try(gitlab_project.workload[0].web_url, null)
}

output "gitlab_members" {
  description = "Map of GitLab username => access_level granted on the stamped project."
  value       = local.gitlab_members_by_username
}

output "plan_service_account_emails" {
  description = "Map of environment => read-only plan service account email."
  value       = { for k, sa in google_service_account.plan : k => sa.email }
}

output "noncompliant" {
  description = "List of IGB non-compliance findings for an adopted landing zone (empty for greenfield or fully compliant landing zones)."
  value       = local.adopted_noncompliant
}

output "wif_binding_checklist" {
  description = "Post-apply checklist for WIF and CI."
  value = {
    gitlab_project = try(gitlab_project.workload[0].path_with_namespace, null)
    service_accounts = {
      for k, sa in google_service_account.deploy : k => {
        deploy = sa.email
        plan   = google_service_account.plan[k].email
      }
    }
    wif_bindings = local.gitlab_repo_enabled && var.enable_wif_bindings ? {
      for k, binding in google_service_account_iam_member.deploy_wif :
      k => {
        deploy = binding.member
        plan   = google_service_account_iam_member.plan_wif[k].member
      }
    } : {}
    ci_variables = local.gitlab_repo_enabled ? merge(
      {
        for k, sa in google_service_account.deploy :
        "SERVICE_ACCOUNT_${upper(replace(k, "-", "_"))}" => sa.email
      },
      {
        for k, sa in google_service_account.plan :
        "PLAN_SERVICE_ACCOUNT_${upper(replace(k, "-", "_"))}" => sa.email
      },
      {
        WIF_POOL_PROVIDER = var.wif_pool_provider
        WIF_POOL_AUDIENCE = var.wif_pool_audience
      }
    ) : {}
    steps = !local.gitlab_repo_enabled ? [
      "GitLab workload repository and CI service accounts are disabled (adopted.gitlab_repo_enabled = false).",
      ] : var.enable_wif_bindings ? [
      "Deploy SA per env: WIF allows only subject <gitlab project id>::<ref> of the protected branch that applies the env (default branch, or the env branch for the branches layout).",
      "Plan SA per env: WIF allows any pipeline of the GitLab project (attribute.repository); roles are read-only.",
      "Verify a merge request pipeline can plan and that apply on the protected branch can deploy.",
      ] : [
      "WIF bindings skipped (enable_wif_bindings = false). Bind manually if needed.",
    ]
  }
}
