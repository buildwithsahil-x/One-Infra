# One Infra — Master Project
# Bootstrap resources in pj-becfr-v1-one-infra-master

Central FinOps notification channel consumed by consumer landing-zone modules.

Enables Google APIs needed by factory / landing-zone CI identities hosted here
(notably Cloud Billing and Cloud Billing Budget, so stamped consumer projects can
attach a billing account and create FinOps budgets).

Factory CI service accounts (`sa-one-infra-<factory>-fty`) are **not** created here —
the `landing-zone-factory` module creates them in this master project when a factory LZ is stamped.

This root grants the **landing-zone-factory control-plane SA** (`landing_zone_factory_service_account`) the project roles it needs to stamp those SAs and read the FinOps notification channel:

- `roles/iam.serviceAccountAdmin`
- `roles/monitoring.notificationChannelViewer`

Folder creator / billing-account association roles stay outside this repo.

## Plan identities for the control-plane roots

`plan-identities.tf` creates a read-only service account per control-plane root
(`sa-one-infra-lz-pln` for `factories/landing-zone-factory`, `sa-one-infra-master-pln`
for this repo), usable by any pipeline of that GitLab project, with Viewer and
Security Reviewer on this project. Merge request pipelines plan with it when the
GitLab project has the CI variable `PLAN_SERVICE_ACCOUNT`; without it they fall
back to the deploy identity, which only the protected main branch can use.
Read access outside this project (Belgium folders, billing account) is granted by Security.

## Outputs

- `finops_notification_channel_id` — pass into consumer LZ factory tfvars
- `master_project_id`
- `control_plane_plan_service_accounts`: value for `PLAN_SERVICE_ACCOUNT` per root
