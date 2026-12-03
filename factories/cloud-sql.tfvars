# Product factory - Cloud SQL (module: modules/cloud-sql, state: factories-cloud-sql).
# CI SA stays in master. Cloud SQL Admin API is enabled on master so factory
# applies can call sqladmin (instance still lives in the consumer project).
# Skeleton is bootstrap-only. Adding a state group here when the factory repo
# already has its files also needs import blocks for those files.

factory_name               = "cloudsql"
gitlab_group_id            = 1922 # other/technology-and-operations-cloud/one-infra/factories
gitlab_project_name        = "cloud-sql-factory"
master_project_id          = "pj-becfr-v1-one-infra-master"
gitlab_project_description = "One Infra Cloud SQL factory - provisions Cloud SQL into consumer projects"
state_groups = {
  projects = {}
}
gitlab_members = {}
