# Sandbox consumer landing zone (state: workloads-sbx)

app_name            = "sbx"
gitlab_group_id     = 1970 # other/technology-and-operations-cloud/one-infra/sandbox
gitlab_project_name = "sbx-infra"
environments        = ["dev", "prod"]
folder_ids = {
  dev  = "folders/1077355572750"
  prod = "folders/1077355572750"
}

# Google Groups granted roles/viewer on each GCP project.
# Empty = skip that IAM path. Replace with a real group to exercise Viewer bindings.
human_group_emails = []

deploy_sa_roles         = ["roles/editor"]
budget_amount           = 50
budget_currency_code    = "EUR"
budget_alert_thresholds = [0.5, 0.9, 1.0]

activate_apis = [
  "compute.googleapis.com",
  "iam.googleapis.com",
  "cloudresourcemanager.googleapis.com",
  "serviceusage.googleapis.com",
  "logging.googleapis.com",
  "monitoring.googleapis.com",
  "sqladmin.googleapis.com",
  "secretmanager.googleapis.com",
]

gitlab_project_description = "One Infra sandbox workload landing zone (directories layout)"
pipeline_include_ref       = "v0.3.0"
pipeline_layout            = "directories"

# Direct memberships only for users who do not already inherit enough access
# from the parent group. Empty = skip (avoids GitLab 400 when inherited role
# is already Owner/Maintainer or higher).
gitlab_members = {}
