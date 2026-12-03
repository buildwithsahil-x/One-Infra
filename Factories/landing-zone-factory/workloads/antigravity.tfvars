# Consumer landing zone: antigravity (state: workloads-antigravity)
# Freshservice SR-1217197, requested by Robert Nitsche.
# Use: AntiGravity for software development. Networking requested separately.

app_name                   = "antigravity"
gitlab_group_id            = 16 # TODO: confirm, SR value; other LZs use 1970 (one-infra/sandbox)
gitlab_project_name        = "antigravity-infra"
gitlab_project_description = "One Infra workload landing zone - AntiGravity (SR-1217197, Robert Nitsche)"

environments = ["dev"]
folder_ids = {
  dev = "folders/586967896504" # Belgium / fo-becfr-dev / fo-becfr-v2-dev / fo-becfr-v2-dev-it
}

# None requested. Without a group, nobody gets console access to the project.
human_group_emails = []

budget_amount        = 300
budget_currency_code = "EUR"

pipeline_layout      = "directories"
pipeline_include_ref = "v0.4.0" # latest workload pipeline tag (request schema constant)

gitlab_members = {}
