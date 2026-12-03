variable "master_project_id" {
  type        = string
  description = "Central IT Cloud master project ID where bootstrap resources live."
  default     = "pj-becfr-v1-one-infra-master"
}

variable "finops_email" {
  type        = string
  description = "Central corporate FinOps alerting destination email."
}

variable "landing_zone_factory_service_account" {
  type        = string
  description = "Control-plane CI SA for factories/landing-zone-factory (creates stamped factory SAs in this project and reads the FinOps channel)."
  default     = "sa-one-infra-lz-fty@pj-becfr-v1-one-infra-master.iam.gserviceaccount.com"
}

variable "control_plane_roots" {
  type        = map(string)
  description = "Control-plane roots that get a read-only plan identity: short name (used in sa-one-infra-<name>-pln) => GitLab project path."
  default = {
    lz     = "other/technology-and-operations-cloud/one-infra/factories/landing-zone-factory"
    master = "other/technology-and-operations-cloud/one-infra/master-project"
  }
}

variable "wif_pool_name" {
  type        = string
  description = "Shared GitLab workload identity pool (projects/<number>/locations/global/workloadIdentityPools/<id>)."
  default     = "projects/390796987105/locations/global/workloadIdentityPools/gitlab-pool-923ce682"
}
