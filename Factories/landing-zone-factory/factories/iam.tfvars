# Project and folder level IAM for Carrefour Belgium (state: factories-iam).
# One state per GCP project (projects/<project_id>.tfvars) and one per folder
# (folders/<folder_number>.tfvars).

factory_name               = "iam"
gitlab_group_id            = 1922 # other/technology-and-operations-cloud/one-infra/factories
gitlab_project_name        = "iam-factory"
master_project_id          = "pj-becfr-v1-one-infra-master"
gitlab_project_description = "One Infra IAM factory - project and folder level IAM for Carrefour Belgium"
state_groups = {
  projects = {}
  # Folder applies will need Security approval: add the Security approver
  # group (GitLab full path) under deploy_approvers.groups once it exists.
  # Until then any Maintainer can run folder applies.
  folders = {}
}
gitlab_members = {}
