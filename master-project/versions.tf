terraform {
  required_version = ">= 1.5.0"

  backend "http" {}

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 5.0.0"
    }
  }
}

provider "google" {
  project = var.master_project_id
}
