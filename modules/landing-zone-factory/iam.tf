locals {
  factory_sa_account_id = "sa-one-infra-${var.factory_name}-fty"
  plan_sa_account_id    = "sa-one-infra-${var.factory_name}-pln"
}

# Factory CI identity lives in the master project (not in a per-factory house project).
# Org/folder IAM is granted by Security; this module only creates the service account.
resource "google_service_account" "factory" {
  project      = var.master_project_id
  account_id   = local.factory_sa_account_id
  display_name = "One Infra factory (${var.factory_name})"
  description  = "CI identity for the ${var.factory_name} factory. WIF-bound to the factory GitLab project at bootstrap; org/folder roles granted by Security."
}

# Read-only identity for plan jobs (also on merge requests). Security grants it
# read-only org/folder roles; the factory SA above stays limited to the
# protected default branch.
resource "google_service_account" "plan" {
  project      = var.master_project_id
  account_id   = local.plan_sa_account_id
  display_name = "One Infra factory plan (${var.factory_name})"
  description  = "Read-only CI identity for plan jobs of the ${var.factory_name} factory. Read-only org/folder roles granted by Security."
}

