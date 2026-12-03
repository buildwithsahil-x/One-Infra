output "factory" {
  description = "Outputs from the stamped factory landing zone."
  value = {
    factory_service_account_email = module.factory.factory_service_account_email
    master_project_id             = module.factory.master_project_id
    gitlab_project_path           = module.factory.gitlab_project_path
    gitlab_project_web_url        = module.factory.gitlab_project_web_url
    wif_binding_checklist         = module.factory.wif_binding_checklist
  }
}
