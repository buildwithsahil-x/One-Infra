resource "google_service_account" "deploy" {
  for_each = local.gitlab_repo_enabled ? local.project_ids : {}

  project      = google_project.env[each.key].project_id
  account_id   = "sa-tf-deploy"
  display_name = "Terraform deploy (${var.app_name}/${each.key})"
  description  = "CI deploy identity for One Infra workload landing zone. WIF-bound to the stamped GitLab project at bootstrap."

  depends_on = [google_project_service.apis]
}

# Read-only identity for plan jobs. Usable from every pipeline of the GitLab
# project (including merge requests); the deploy identity is not.
resource "google_service_account" "plan" {
  for_each = local.gitlab_repo_enabled ? local.project_ids : {}

  project      = google_project.env[each.key].project_id
  account_id   = "sa-tf-plan"
  display_name = "Terraform plan (${var.app_name}/${each.key})"
  description  = "Read-only CI identity for plan jobs of the One Infra workload landing zone."

  depends_on = [google_project_service.apis]
}

resource "google_project_iam_member" "plan_roles" {
  for_each = local.gitlab_repo_enabled ? {
    for pair in setproduct(keys(local.project_ids), var.plan_sa_roles) :
    "${pair[0]}:${pair[1]}" => {
      env  = pair[0]
      role = pair[1]
    }
  } : {}

  project = google_project.env[each.value.env].project_id
  role    = each.value.role
  member  = "serviceAccount:${google_service_account.plan[each.value.env].email}"
}

resource "google_project_iam_member" "deploy_roles" {
  for_each = local.gitlab_repo_enabled ? {
    for pair in setproduct(keys(local.project_ids), var.deploy_sa_roles) :
    "${pair[0]}:${pair[1]}" => {
      env  = pair[0]
      role = pair[1]
    }
  } : {}

  project = google_project.env[each.value.env].project_id
  role    = each.value.role
  member  = "serviceAccount:${google_service_account.deploy[each.value.env].email}"
}

resource "google_project_iam_member" "human_viewer" {
  for_each = {
    for pair in setproduct(keys(local.project_ids), var.human_group_emails) :
    "${pair[0]}:${pair[1]}" => {
      env   = pair[0]
      email = pair[1]
    }
  }

  project = google_project.env[each.value.env].project_id
  role    = "roles/viewer"
  member  = "group:${each.value.email}"
}

# GCP grants the project creator roles/owner. The stamping identity keeps its
# folder-level roles (project IAM, service usage, ...), so drop the standing
# Owner once the greenfield project baseline is in place. Skipped for adopted
# projects (which were not created by this identity).
resource "google_project_iam_member_remove" "creator_owner" {
  for_each = var.project_creator_member != null && var.adopted == null ? local.project_ids : {}

  project = google_project.env[each.key].project_id
  role    = "roles/owner"
  member  = var.project_creator_member

  depends_on = [
    google_project_service.apis,
    google_project_iam_member.deploy_roles,
    google_project_iam_member.plan_roles,
    google_project_iam_member.human_viewer,
    google_service_account_iam_member.deploy_wif,
    google_service_account_iam_member.plan_wif,
    google_billing_budget.env,
  ]
}
