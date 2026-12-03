locals {
  built_in_users = { for k, v in var.users : k => v if v.type == "BUILT_IN" }

  # Service account users: callers pass the full email. PostgreSQL database
  # usernames drop the ".gserviceaccount.com" suffix; MySQL takes the full email.
  # A suffix-less name (older PostgreSQL style) is still accepted.
  iam_sa_users = {
    for k, v in var.users : k => {
      email = endswith(v.name, ".gserviceaccount.com") ? v.name : "${v.name}.gserviceaccount.com"
    } if v.type == "CLOUD_IAM_SERVICE_ACCOUNT"
  }
}

# Always generate for every BUILT_IN user (for_each keys must not depend on
# ephemeral var.user_passwords_wo). Overrides still win in password_wo below.
ephemeral "random_password" "built_in_user" {
  for_each = local.built_in_users

  length           = 32
  special          = true
  override_special = "!#%*-_=+?"
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "google_sql_user" "app_user" {
  for_each = var.users

  name     = each.value.type == "CLOUD_IAM_SERVICE_ACCOUNT" && local.is_postgres ? trimsuffix(each.value.name, ".gserviceaccount.com") : each.value.name
  instance = google_sql_database_instance.primary.name
  project  = var.project_id
  type     = each.value.type
  host     = each.value.host

  # Only BUILT_IN users authenticate with a password; IAM users are ignored by the API.
  # password_wo (write-only) keeps the plaintext value out of Terraform state entirely.
  password_wo = each.value.type == "BUILT_IN" ? (
    contains(keys(var.user_passwords_wo), each.key)
    ? var.user_passwords_wo[each.key]
    : ephemeral.random_password.built_in_user[each.key].result
  ) : null
  password_wo_version = each.value.type == "BUILT_IN" ? lookup(var.user_passwords_wo_version, each.key, 1) : null

  # deletion_policy is intentionally left unset: the provider only accepts "ABANDON" as an
  # explicit override, and the IGB decision for this field is the default delete-on-destroy
  # behavior (documented as "DELETE"), not ABANDON.

  dynamic "password_policy" {
    for_each = each.value.password_policy != null ? [each.value.password_policy] : []
    content {
      allowed_failed_attempts      = password_policy.value.allowed_failed_attempts
      enable_failed_attempts_check = password_policy.value.enable_failed_attempts_check
      enable_password_verification = password_policy.value.enable_password_verification
      password_expiration_duration = password_policy.value.password_expiration_duration
    }
  }

  lifecycle {
    precondition {
      condition     = each.value.host == null || local.is_mysql
      error_message = "User \"${each.key}\" sets host, but host is only supported for MySQL instances; leave it null for PostgreSQL."
    }
  }
}

# BUILT_IN user passwords are also synced to Secret Manager, mirroring the root
# superuser (root_password.tf), so consumers have a durable place to retrieve
# them without either value ever touching Terraform state.
resource "google_secret_manager_secret" "user_password" {
  for_each = local.built_in_users

  secret_id = "${var.name}-user-${each.key}-password"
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

resource "google_secret_manager_secret_version" "user_password" {
  for_each = local.built_in_users

  secret = google_secret_manager_secret.user_password[each.key].id

  secret_data_wo         = contains(keys(var.user_passwords_wo), each.key) ? var.user_passwords_wo[each.key] : ephemeral.random_password.built_in_user[each.key].result
  secret_data_wo_version = lookup(var.user_passwords_wo_version, each.key, 1)
}
