# APIs required for factory / LZ CI SAs hosted in this project (e.g. linking
# billing and creating consumer budgets when stamping landing zones).
resource "google_project_service" "apis" {
  for_each = toset([
    "billingbudgets.googleapis.com",
    "cloudbilling.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "serviceusage.googleapis.com",
    "monitoring.googleapis.com",
    # Factory SAs hosted here call product APIs (Cloud SQL Admin treats the SA
    # home project as the API consumer). Instance billing stays on the workload project.
    "sqladmin.googleapis.com",
  ])

  project            = var.master_project_id
  service            = each.value
  disable_on_destroy = false
}

resource "google_monitoring_notification_channel" "central_finops" {
  project      = var.master_project_id
  display_name = "Central FinOps Alerting Channel"
  type         = "email"

  labels = {
    email_address = var.finops_email
  }

  enabled = true

  depends_on = [google_project_service.apis]
}

# Project-scoped rights for the landing-zone-factory control-plane CI SA.
# Folder / billing-account IAM is granted outside this root (Security / helpdesk).
locals {
  landing_zone_factory_member = "serviceAccount:${var.landing_zone_factory_service_account}"

  landing_zone_factory_project_roles = toset([
    # Create sa-one-infra-<factory>-fty when stamping factory landing zones.
    "roles/iam.serviceAccountAdmin",
    # Attach the central FinOps channel to consumer budgets.
    "roles/monitoring.notificationChannelViewer",
  ])
}

resource "google_project_iam_member" "landing_zone_factory" {
  for_each = local.landing_zone_factory_project_roles

  project = var.master_project_id
  role    = each.value
  member  = local.landing_zone_factory_member

  depends_on = [google_project_service.apis]
}
