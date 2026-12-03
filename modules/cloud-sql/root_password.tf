locals {
  # Cloud SQL's built-in superuser name differs by engine; SQL Server (which uses
  # a dedicated root_password argument instead) is out of scope for this module.
  root_username = local.is_mysql ? "root" : "postgres"
}

ephemeral "random_password" "root" {
  length           = 32
  special          = true
  override_special = "!#%*-_=+?"
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "google_secret_manager_secret" "root_password" {
  secret_id = "${var.name}-root-password"
  project   = var.project_id
  labels    = local.effective_labels

  replication {
    user_managed {
      replicas {
        location = "europe-west1"
      }
    }
  }
}

resource "google_secret_manager_secret_version" "root_password" {
  secret = google_secret_manager_secret.root_password.id

  secret_data_wo         = ephemeral.random_password.root.result
  secret_data_wo_version = var.root_password_wo_version
}

resource "google_sql_user" "root" {
  name     = local.root_username
  instance = google_sql_database_instance.primary.name
  project  = var.project_id
  type     = "BUILT_IN"

  password_wo         = ephemeral.random_password.root.result
  password_wo_version = var.root_password_wo_version
}
