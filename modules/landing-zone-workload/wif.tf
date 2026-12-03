locals {
  wif_pool_parts = regex(
    "^//iam\\.googleapis\\.com/projects/([0-9]+)/locations/global/workloadIdentityPools/([^/]+)/providers/([^/]+)$",
    var.wif_pool_provider,
  )
  wif_pool_project_number = local.wif_pool_parts[0]
  wif_pool_id             = local.wif_pool_parts[1]
  wif_pool_name           = "projects/${local.wif_pool_project_number}/locations/global/workloadIdentityPools/${local.wif_pool_id}"

  # The shared GitLab provider maps google.subject = "<gitlab project id>::<ref>".
  # Deploy identity: only pipelines on the protected ref that applies each env
  # (default branch for directories, the env branch for branches) may use it.
  deploy_wif_refs = local.gitlab_repo_enabled ? {
    for env in var.environments :
    env => var.pipeline_layout == "branches" ? env : gitlab_project.workload[0].default_branch
  } : {}
  deploy_wif_members = {
    for env, ref in local.deploy_wif_refs :
    env => "principal://iam.googleapis.com/${local.wif_pool_name}/subject/${gitlab_project.workload[0].id}::${ref}"
  }

  # Plan identity: any pipeline of this GitLab project (read-only roles only).
  plan_wif_member = local.gitlab_repo_enabled ? "principalSet://iam.googleapis.com/${local.wif_pool_name}/attribute.repository/${gitlab_project.workload[0].path_with_namespace}" : ""
}

resource "google_service_account_iam_member" "deploy_wif" {
  for_each = local.gitlab_repo_enabled && var.enable_wif_bindings ? google_service_account.deploy : {}

  service_account_id = each.value.name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.deploy_wif_members[each.key]
}

resource "google_service_account_iam_member" "plan_wif" {
  for_each = local.gitlab_repo_enabled && var.enable_wif_bindings ? google_service_account.plan : {}

  service_account_id = each.value.name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.plan_wif_member
}
