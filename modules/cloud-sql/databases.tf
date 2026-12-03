locals {
  # IGB decision: DEV/TEST allow normal deletion; PROD must not drop the logical
  # database on plan execution, so it's abandoned instead (data stays behind).
  database_deletion_policy = var.environment == "PROD" ? "ABANDON" : "DELETE"
}

resource "google_sql_database" "database" {
  for_each = var.databases

  name      = each.value.name
  instance  = google_sql_database_instance.primary.name
  project   = var.project_id
  charset   = each.value.charset
  collation = each.value.collation

  deletion_policy = local.database_deletion_policy

  lifecycle {
    precondition {
      condition     = !local.is_postgres || each.value.charset == null || each.value.charset == "UTF8"
      error_message = "Database \"${each.key}\": PostgreSQL only supports charset = \"UTF8\" at creation time."
    }
    precondition {
      condition     = !local.is_postgres || each.value.collation == null || each.value.collation == "en_US.UTF8"
      error_message = "Database \"${each.key}\": PostgreSQL only supports collation = \"en_US.UTF8\" at creation time."
    }
  }
}
