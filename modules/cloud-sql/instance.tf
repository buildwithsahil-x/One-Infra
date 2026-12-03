locals {
  is_mysql    = startswith(var.database_version, "MYSQL")
  is_postgres = startswith(var.database_version, "POSTGRES")

  # DR baseline per IGB decision: backups disabled in DEV, enabled in TEST/PROD; PITR only in PROD.
  backup_enabled = var.environment != "DEV"
  pitr_enabled   = var.environment == "PROD"

  binary_log_enabled             = local.is_mysql ? local.pitr_enabled : null
  point_in_time_recovery_enabled = local.is_postgres ? local.pitr_enabled : null

  backup_retention_days = var.environment == "PROD" ? 14 : 7

  # IGB-suggested disk_type preference by environment, used only when the consumer
  # doesn't explicitly set var.disk_type.
  effective_disk_type = coalesce(var.disk_type, var.environment == "PROD" ? "PD_SSD" : "PD_HDD")

  # settings.tier allow-list per IGB decision:
  #  DEV: shared-core only. TEST: shared-core or any db-custom-*. PROD: db-custom-* with >= 2 vCPU.
  tier_is_shared_core = contains(["db-f1-micro", "db-g1-small"], var.tier)
  tier_is_custom      = can(regex("^db-custom-[0-9]+-", var.tier))
  tier_custom_vcpus   = local.tier_is_custom ? tonumber(regex("^db-custom-([0-9]+)-", var.tier)[0]) : null

  # IGB baseline: PROD defaults to 3 days of transaction log retention unless
  # the consumer explicitly overrides it; DEV/TEST stay unopinionated (null).
  # Written as an explicit conditional rather than coalesce(), which errors
  # if every argument evaluates to null (the common DEV/TEST case here).
  effective_transaction_log_retention_days = (
    var.transaction_log_retention_days != null
    ? var.transaction_log_retention_days
    : (var.environment == "PROD" ? 3 : null)
  )

  # FinOps: env is derived from var.environment (dev/test/prod). Module wins
  # if the caller also sets env in user_labels.
  effective_labels = merge(var.user_labels, {
    env = lower(var.environment)
  })

  # IAM database authentication: any CLOUD_IAM_* user needs the engine flag on,
  # otherwise the user exists but cannot log in. Module wins over database_flags.
  iam_db_users = { for k, v in var.users : k => v if v.type != "BUILT_IN" }
  iam_auth_flags = length(local.iam_db_users) > 0 ? {
    (local.is_mysql ? "cloudsql_iam_authentication" : "cloudsql.iam_authentication") = "on"
  } : {}
  effective_database_flags = merge(var.database_flags, local.iam_auth_flags)
}

resource "google_sql_database_instance" "primary" {
  name                = lower(var.name)
  project             = var.project_id
  region              = "europe-west1"
  database_version    = var.database_version
  maintenance_version = var.maintenance_version

  # Terraform-level guard: prevents `terraform destroy` from dropping the instance.
  deletion_protection = var.deletion_protection

  settings {
    tier              = var.tier
    edition           = var.edition
    availability_type = var.availability_type

    disk_type             = local.effective_disk_type
    disk_size             = var.disk_size
    disk_autoresize       = true
    disk_autoresize_limit = var.disk_autoresize_limit

    # GCP API-level deletion protection, separate from the Terraform-level guard above.
    deletion_protection_enabled = var.deletion_protection

    user_labels = local.effective_labels

    # OPEN fields (IGB: "ANY - No opinionated value") - free-form pass-through,
    # null leaves the Cloud SQL API default in place.
    activation_policy            = var.activation_policy
    collation                    = var.collation
    connector_enforcement        = var.connector_enforcement
    enable_google_ml_integration = var.enable_google_ml_integration
    enable_dataplex_integration  = var.enable_dataplex_integration
    pricing_plan                 = var.pricing_plan
    time_zone                    = var.time_zone

    ip_configuration {
      ipv4_enabled                                  = false
      private_network                               = var.private_network
      ssl_mode                                      = "ENCRYPTED_ONLY"
      allocated_ip_range                            = var.allocated_ip_range
      enable_private_path_for_google_cloud_services = var.enable_private_path_for_google_cloud_services

      dynamic "psc_config" {
        for_each = var.psc_config != null ? [var.psc_config] : []
        content {
          psc_enabled               = psc_config.value.psc_enabled
          allowed_consumer_projects = psc_config.value.allowed_consumer_projects
          network_attachment_uri    = psc_config.value.network_attachment_uri
        }
      }
    }

    backup_configuration {
      enabled                        = local.backup_enabled
      binary_log_enabled             = local.binary_log_enabled
      point_in_time_recovery_enabled = local.point_in_time_recovery_enabled
      transaction_log_retention_days = local.effective_transaction_log_retention_days

      backup_retention_settings {
        retained_backups = local.backup_retention_days
      }
    }

    dynamic "database_flags" {
      for_each = local.effective_database_flags
      content {
        name  = database_flags.key
        value = database_flags.value
      }
    }

    dynamic "location_preference" {
      for_each = var.location_preference != null ? [var.location_preference] : []
      content {
        zone                   = location_preference.value.zone
        secondary_zone         = location_preference.value.secondary_zone
        follow_gae_application = location_preference.value.follow_gae_application
      }
    }

    dynamic "maintenance_window" {
      for_each = var.maintenance_window != null ? [var.maintenance_window] : []
      content {
        day          = maintenance_window.value.day
        hour         = maintenance_window.value.hour
        update_track = maintenance_window.value.update_track
      }
    }

    dynamic "deny_maintenance_period" {
      for_each = var.deny_maintenance_period != null ? [var.deny_maintenance_period] : []
      content {
        start_date = deny_maintenance_period.value.start_date
        end_date   = deny_maintenance_period.value.end_date
        time       = deny_maintenance_period.value.time
      }
    }

    dynamic "insights_config" {
      for_each = var.insights_config != null ? [var.insights_config] : []
      content {
        query_insights_enabled  = insights_config.value.query_insights_enabled
        query_plans_per_minute  = insights_config.value.query_plans_per_minute
        query_string_length     = insights_config.value.query_string_length
        record_application_tags = insights_config.value.record_application_tags
        record_client_address   = insights_config.value.record_client_address
      }
    }

    dynamic "password_validation_policy" {
      for_each = var.password_validation_policy != null ? [var.password_validation_policy] : []
      content {
        enable_password_policy      = password_validation_policy.value.enable_password_policy
        complexity                  = password_validation_policy.value.complexity
        disallow_username_substring = password_validation_policy.value.disallow_username_substring
        min_length                  = password_validation_policy.value.min_length
        password_change_interval    = password_validation_policy.value.password_change_interval
        reuse_interval              = password_validation_policy.value.reuse_interval
      }
    }

    dynamic "advanced_machine_features" {
      for_each = var.advanced_machine_features != null ? [var.advanced_machine_features] : []
      content {
        threads_per_core = advanced_machine_features.value.threads_per_core
      }
    }
  }

  dynamic "clone" {
    for_each = var.clone != null ? [var.clone] : []
    content {
      source_instance_name = clone.value.source_instance_name
      point_in_time        = clone.value.point_in_time
      preferred_zone       = clone.value.preferred_zone
      allocated_ip_range   = clone.value.allocated_ip_range
      database_names       = clone.value.database_names
    }
  }

  dynamic "restore_backup_context" {
    for_each = var.restore_backup_context != null ? [var.restore_backup_context] : []
    content {
      backup_run_id = restore_backup_context.value.backup_run_id
      instance_id   = restore_backup_context.value.instance_id
      project       = restore_backup_context.value.project
    }
  }

  lifecycle {
    precondition {
      condition     = contains(["DEV", "TEST"], var.environment) ? var.availability_type == "ZONAL" : true
      error_message = "DEV and TEST instances must use availability_type = ZONAL to avoid the 2x regional cost multiplier."
    }
    precondition {
      condition     = var.clone == null || var.restore_backup_context == null
      error_message = "Only one of var.clone or var.restore_backup_context may be set at a time."
    }
    precondition {
      condition = (
        var.environment == "DEV" ? local.tier_is_shared_core :
        var.environment == "TEST" ? (local.tier_is_shared_core || local.tier_is_custom) :
        (local.tier_is_custom && local.tier_custom_vcpus >= 2)
      )
      error_message = "tier must be db-f1-micro/db-g1-small in DEV; db-g1-small or any db-custom-* in TEST; a db-custom-* tier with at least 2 vCPU in PROD."
    }
    precondition {
      condition     = var.edition != "ENTERPRISE_PLUS" || var.environment == "PROD"
      error_message = "edition = ENTERPRISE_PLUS is only permitted when environment = PROD."
    }
    precondition {
      condition     = local.effective_disk_type == "PD_SSD" ? var.disk_size >= 10 : var.disk_size >= 20
      error_message = "disk_size must be >= 10 GB for PD_SSD or >= 20 GB for PD_HDD."
    }
    precondition {
      condition     = try(var.location_preference.zone == null || startswith(var.location_preference.zone, "europe-west1"), true)
      error_message = "location_preference.zone must be a zone within europe-west1 (the instance's fixed region)."
    }
    precondition {
      condition     = try(var.location_preference.secondary_zone == null || var.availability_type == "REGIONAL", true)
      error_message = "location_preference.secondary_zone is only meaningful when availability_type = REGIONAL."
    }
    precondition {
      condition     = var.deny_maintenance_period == null || var.environment == "PROD"
      error_message = "deny_maintenance_period is a PROD-only concept per the IGB decision; leave it null for DEV/TEST."
    }
  }
}
