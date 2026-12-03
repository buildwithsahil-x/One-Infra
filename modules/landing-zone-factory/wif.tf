locals {
  wif_pool_parts = regex(
    "^//iam\\.googleapis\\.com/projects/([0-9]+)/locations/global/workloadIdentityPools/([^/]+)/providers/([^/]+)$",
    var.wif_pool_provider,
  )
  wif_pool_project_number = local.wif_pool_parts[0]
  wif_pool_id             = local.wif_pool_parts[1]

  gitlab_project_path = gitlab_project.factory.path_with_namespace

  wif_pool_name = "projects/${local.wif_pool_project_number}/locations/global/workloadIdentityPools/${local.wif_pool_id}"

  # Plan identity: any pipeline of the factory repo.
  wif_principal_set_gitlab_project = "principalSet://iam.googleapis.com/${local.wif_pool_name}/attribute.repository/${local.gitlab_project_path}"

  # Deploy identity: only pipelines on the protected default branch. The shared
  # GitLab provider maps google.subject = "<gitlab project id>::<ref>".
  wif_principal_default_branch = "principal://iam.googleapis.com/${local.wif_pool_name}/subject/${gitlab_project.factory.id}::${gitlab_project.factory.default_branch}"
}

# Factory (deploy) SA: protected default branch only.
resource "google_service_account_iam_member" "gitlab_wif" {
  count = var.enable_wif_bindings ? 1 : 0

  service_account_id = google_service_account.factory.name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.wif_principal_default_branch
}

# Plan SA: any pipeline of the factory repo.
resource "google_service_account_iam_member" "plan_wif" {
  count = var.enable_wif_bindings ? 1 : 0

  service_account_id = google_service_account.plan.name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.wif_principal_set_gitlab_project
}
