# Consumer (workload) landing zone, state group "workloads".
# Planned once per target with -var-file=<app_name>.tfvars,
# -var=target_id=<app_name> and GitLab state workloads-<app_name>.

# Automatically import existing GCP projects when var.adopted is set.
# Once imported into state, Terraform treats these blocks as no-ops.
import {
  for_each = var.adopted != null ? {
    for env, p in var.adopted.projects : env => p.project_id
  } : {}
  to = module.landing_zone.google_project.env[each.key]
  id = "projects/${each.value}"
}

# Automatically import existing FinOps billing budgets when billing_budget_name is provided.
import {
  for_each = var.adopted != null ? {
    for env, p in var.adopted.projects : env => p.billing_budget_name
    if p.billing_budget_name != null
  } : {}
  to = module.landing_zone.google_billing_budget.env[each.key]
  id = each.value
}

module "landing_zone" {
  source = "git::https://carrefour-be.gitlab.host/other/technology-and-operations-cloud/one-infra/modules/landing-zone-workload.git?ref=v0.4.0"

  app_name                       = coalesce(var.app_name, var.target_id)
  gitlab_group_id                = var.gitlab_group_id
  gitlab_project_name            = coalesce(var.gitlab_project_name, var.target_id)
  environments                   = var.environments
  folder_ids                     = var.folder_ids
  billing_account                = var.billing_account
  human_group_emails             = var.human_group_emails
  budget_amount                  = var.budget_amount
  budget_currency_code           = var.budget_currency_code
  finops_notification_channel_id = var.finops_notification_channel_id
  deploy_sa_roles                = var.deploy_sa_roles
  plan_sa_roles                  = var.plan_sa_roles
  budget_alert_thresholds        = var.budget_alert_thresholds
  activate_apis                  = var.activate_apis
  gitlab_project_description     = var.gitlab_project_description
  pipeline_include_ref           = coalesce(var.pipeline_include_ref, "v0.4.0")
  pipeline_layout                = var.pipeline_layout
  deploy_approvers               = var.deploy_approvers
  project_deletion_policy        = var.project_deletion_policy
  gitlab_members                 = var.gitlab_members
  project_creator_member         = "serviceAccount:${var.lz_factory_service_account}"
  adopted                        = var.adopted
}
