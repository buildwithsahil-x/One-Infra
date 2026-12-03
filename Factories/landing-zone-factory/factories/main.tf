# Factory landing zone, state group "factories".
# Planned once per target with -var-file=<factory_key>.tfvars,
# -var=target_id=<factory_key> and GitLab state factories-<factory_key>.

module "factory" {
  source = "git::https://carrefour-be.gitlab.host/other/technology-and-operations-cloud/one-infra/modules/landing-zone-factory.git?ref=v0.5.5"

  factory_name               = var.factory_name
  gitlab_group_id            = var.gitlab_group_id
  gitlab_project_name        = var.gitlab_project_name
  master_project_id          = var.master_project_id
  gitlab_project_description = var.gitlab_project_description
  pipeline_include_ref       = var.pipeline_include_ref
  state_groups               = var.state_groups
  gitlab_members             = var.gitlab_members
}
