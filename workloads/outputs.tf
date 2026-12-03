output "landing_zone" {
  description = "Outputs from the stamped consumer landing zone."
  value = {
    project_ids                   = module.landing_zone.project_ids
    deploy_service_account_emails = module.landing_zone.deploy_service_account_emails
    gitlab_project_path           = module.landing_zone.gitlab_project_path
    gitlab_project_web_url        = module.landing_zone.gitlab_project_web_url
    wif_binding_checklist         = module.landing_zone.wif_binding_checklist
  }
}

output "noncompliant" {
  description = "Non-compliance findings for an adopted landing zone (empty when greenfield or fully compliant)."
  value       = module.landing_zone.noncompliant
}
