terraform {
  # >= 1.11 required for write-only attributes (google_sql_user.password_wo),
  # used to satisfy the IGB requirement that built-in passwords never land in state.
  required_version = ">= 1.11"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 5.0, < 7.0"
    }
    random = {
      source = "hashicorp/random"
      # >= 3.9 is the version this module was verified against for the
      # ephemeral "random_password" resource (avoids random_password.result
      # ever landing in state).
      version = ">= 3.9, < 4.0"
    }
  }
}
