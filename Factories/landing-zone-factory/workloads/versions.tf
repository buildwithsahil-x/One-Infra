terraform {
  required_version = ">= 1.5.0"

  backend "http" {}

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 5.0.0"
    }
    gitlab = {
      source  = "gitlabhq/gitlab"
      version = ">= 16.0.0"
    }
  }
}

# Providers are configured via environment in CI / local apply:
#   google  - GOOGLE_OAUTH_ACCESS_TOKEN (WIF) or ADC
#   gitlab  - GITLAB_BASE_URL + GITLAB_TOKEN (project/group/PAT; not CI_JOB_TOKEN)
provider "google" {}

provider "gitlab" {
  # CI_JOB_TOKEN cannot call GET /user; skip the provider's probe.
  early_auth_check = false
}
