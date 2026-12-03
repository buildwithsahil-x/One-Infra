output "id" {
  description = "Fully qualified instance ID (project/name)."
  value       = google_sql_database_instance.primary.id
}

output "name" {
  description = "Name of the Cloud SQL instance."
  value       = google_sql_database_instance.primary.name
}

output "connection_name" {
  description = "Connection name (project:region:instance), used by the Cloud SQL Auth Proxy."
  value       = google_sql_database_instance.primary.connection_name
}

output "self_link" {
  description = "Self-link of the instance."
  value       = google_sql_database_instance.primary.self_link
}

output "private_ip_address" {
  description = "Private IP address assigned to the instance."
  value       = google_sql_database_instance.primary.private_ip_address
}

output "user_ids" {
  description = "Map of created google_sql_user resource IDs, keyed the same as var.users."
  value       = { for k, v in google_sql_user.app_user : k => v.id }
}

output "database_ids" {
  description = "Map of created google_sql_database resource IDs, keyed the same as var.databases."
  value       = { for k, v in google_sql_database.database : k => v.id }
}

output "root_username" {
  description = "Name of the built-in superuser account (root for MySQL, postgres for PostgreSQL)."
  value       = local.root_username
}

output "root_password_secret_id" {
  description = "Secret Manager secret ID holding the root user's password. The password itself is never in Terraform state or output; fetch it via Secret Manager (e.g. gcloud secrets versions access latest)."
  value       = google_secret_manager_secret.root_password.secret_id
}

output "user_password_secret_ids" {
  description = "Map of Secret Manager secret IDs holding each BUILT_IN user's password, keyed the same as var.users. Only present for users with type = BUILT_IN; IAM users have no password to store."
  value       = { for k, v in google_secret_manager_secret.user_password : k => v.secret_id }
}

output "replica_connection_name" {
  description = "Connection name of the read replica (project:region:instance). Null if var.read_replica is not set."
  value       = var.read_replica != null ? google_sql_database_instance.replica[0].connection_name : null
}

output "replica_self_link" {
  description = "Self-link of the read replica. Null if var.read_replica is not set."
  value       = var.read_replica != null ? google_sql_database_instance.replica[0].self_link : null
}

output "iam_roles_granted" {
  description = "The fixed set of Cloud SQL IAM roles granted to every entry in var.iam_members for this instance's environment. Empty when manage_project_iam = false."
  value       = var.manage_project_iam ? local.iam_roles[var.environment] : []
}
