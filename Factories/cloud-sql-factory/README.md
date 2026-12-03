# cloudsql: One Infra factory landing zone

## Layout

State group `projects`: one Terraform root in `projects/`, one tfvars file and one GitLab
Terraform state per consumer GCP project.

```
projects/
  main.tf variables.tf ...          # root (module cloud-sql, one module call per instance)
  <project_id>.tfvars                # instances of that project; state projects-<project_id>
  EXAMPLE.tfvars.example
request-schema/                      # service catalog request definitions
```

The file name is the GCP project ID: CI passes it as `var.target_id`, and every instance
in the file is created in that project. Only changed project files are planned, so a
change to one project does not refresh the others.

CI identities (in master project `pj-becfr-v1-one-infra-master`), set as GitLab CI/CD
variables at bootstrap:

| Variable | Service account | Used by |
|----------|-----------------|---------|
| `PLAN_SERVICE_ACCOUNT` | `sa-one-infra-cloudsql-pln` (read-only) | plan jobs, also on merge requests |
| `SERVICE_ACCOUNT` (protected) | `sa-one-infra-cloudsql-fty` | manual apply on `main` only |

Cloud SQL Admin API is enabled on the master project (SA home / API consumer for
sqladmin calls). Instance and Secret Manager resources live in the target consumer project.

Module: `modules/cloud-sql` (pinned SemVer via `git::https` in `projects/main.tf`).

## How to work

1. Obtain the Shared VPC `private_network` self-link and PSA `allocated_ip_range` name from Networking for the target consumer project.
2. Add or edit `projects/<project_id>.tfvars` (start from `projects/EXAMPLE.tfvars.example`).
3. Merge request: the pipeline plans that project. After merge: run the manual `projects-<project_id>:apply` job on `main`.
4. To remove all instances of a project: empty the `instances` map in its file, merge and apply, then delete the file in a follow-up merge request. Deleting the file alone does not destroy anything.

## Networking

Owned by the Networking team (Shared VPC attach + PSA range). Not configured in this factory.
Do not use a project default VPC for production-like tests without Networking agreement.
