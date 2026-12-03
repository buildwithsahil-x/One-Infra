# Workload root (branch-based layout)
# CI sets TF_VAR_project_id / TF_VAR_app_name / TF_VAR_environment from the environment branch
# and runs: terraform plan -var-file=<branch>.tfvars
# Add modules/resources below. Put env-specific values in <env>.tfvars (not terraform.tfvars).

