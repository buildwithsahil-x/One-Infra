# Read-only plan identities for the two control-plane roots (this repo and
# factories/landing-zone-factory). Merge request pipelines plan with them; the
# deploy identities stay limited to the protected main branch.
#
# Project-level read access is granted here. Read access outside this project
# (Belgium folders, billing account) is granted by Security.
locals {
  plan_project_roles = toset([
    "roles/viewer",
    # Read IAM policies (project, service accounts) during refresh.
    "roles/iam.securityReviewer",
  ])

  plan_project_bindings = {
    for pair in setproduct(keys(var.control_plane_roots), local.plan_project_roles) :
    "${pair[0]}:${pair[1]}" => { root = pair[0], role = pair[1] }
  }
}

resource "google_service_account" "control_plane_plan" {
  for_each = var.control_plane_roots

  project      = var.master_project_id
  account_id   = "sa-one-infra-${each.key}-pln"
  display_name = "One Infra control-plane plan (${each.key})"
  description  = "Read-only CI identity for plan jobs of ${each.value}."
}

# Any pipeline of the root's GitLab project, including merge requests.
resource "google_service_account_iam_member" "control_plane_plan_wif" {
  for_each = var.control_plane_roots

  service_account_id = google_service_account.control_plane_plan[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${var.wif_pool_name}/attribute.repository/${each.value}"
}

resource "google_project_iam_member" "control_plane_plan" {
  for_each = local.plan_project_bindings

  project = var.master_project_id
  role    = each.value.role
  member  = "serviceAccount:${google_service_account.control_plane_plan[each.value.root].email}"
}
