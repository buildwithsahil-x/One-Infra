locals {
  # Mirrors the primary's tier allow-list locals (instance.tf), applied to
  # read_replica.tier instead of var.tier. Guarded against var.read_replica
  # being null since locals evaluate regardless of the resource's count.
  replica_tier                = var.read_replica != null ? var.read_replica.tier : null
  replica_tier_is_shared_core = local.replica_tier != null ? contains(["db-f1-micro", "db-g1-small"], local.replica_tier) : false
  replica_tier_is_custom      = local.replica_tier != null ? can(regex("^db-custom-[0-9]+-", local.replica_tier)) : false
  replica_tier_custom_vcpus   = local.replica_tier_is_custom ? tonumber(regex("^db-custom-([0-9]+)-", local.replica_tier)[0]) : null
}

resource "google_sql_database_instance" "replica" {
  count = var.read_replica != null ? 1 : 0

  name                 = lower(var.read_replica.name)
  project              = var.project_id
  region               = "europe-west1"
  database_version     = var.database_version
  master_instance_name = google_sql_database_instance.primary.name

  # Terraform-level guard: prevents `terraform destroy` from dropping the replica.
  deletion_protection = var.deletion_protection

  settings {
    tier              = var.read_replica.tier
    edition           = var.edition
    availability_type = var.read_replica.availability_type

    disk_type             = coalesce(var.read_replica.disk_type, local.effective_disk_type)
    disk_size             = coalesce(var.read_replica.disk_size, var.disk_size)
    disk_autoresize       = true
    disk_autoresize_limit = var.disk_autoresize_limit

    deletion_protection_enabled = var.deletion_protection
    user_labels                 = local.effective_labels

    # IAM users replicate from the primary; the replica needs the same flag to accept their logins.
    dynamic "database_flags" {
      for_each = local.iam_auth_flags
      content {
        name  = database_flags.key
        value = database_flags.value
      }
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.private_network
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    dynamic "location_preference" {
      for_each = var.read_replica.zone != null ? [var.read_replica.zone] : []
      content {
        zone = location_preference.value
      }
    }
  }

  # failover_target only applies to MySQL (unsupported for PostgreSQL per provider docs);
  # marks this replica as the promotion target if the primary fails.
  dynamic "replica_configuration" {
    for_each = var.read_replica.failover_target != null ? [var.read_replica.failover_target] : []
    content {
      failover_target = replica_configuration.value
    }
  }

  lifecycle {
    precondition {
      condition     = var.read_replica.zone == null || startswith(var.read_replica.zone, "europe-west1")
      error_message = "read_replica.zone must be within europe-west1 (the primary's fixed region)."
    }
    precondition {
      condition     = var.read_replica.failover_target == null || local.is_mysql
      error_message = "read_replica.failover_target is not supported for PostgreSQL (MySQL only, per provider docs)."
    }
    precondition {
      condition     = local.backup_enabled
      error_message = "Read replicas require automated backups on the primary (settings.backup_configuration.enabled), which is disabled in DEV per the IGB DR policy. Replicas are only supported for TEST/PROD instances."
    }
    precondition {
      condition     = !local.is_mysql || local.binary_log_enabled == true
      error_message = "MySQL read replicas require the primary to have binary logging enabled, which currently only happens when environment = PROD. This module does not support a MySQL replica off a non-PROD primary."
    }
    precondition {
      condition = (
        var.environment == "DEV" ? local.replica_tier_is_shared_core :
        var.environment == "TEST" ? (local.replica_tier_is_shared_core || local.replica_tier_is_custom) :
        (local.replica_tier_is_custom && local.replica_tier_custom_vcpus >= 2)
      )
      error_message = "read_replica.tier must follow the same allow-list as the primary's tier: db-f1-micro/db-g1-small in DEV; db-g1-small or any db-custom-* in TEST; a db-custom-* tier with at least 2 vCPU in PROD."
    }
    precondition {
      condition     = lower(var.read_replica.name) != lower(var.name)
      error_message = "read_replica.name must be different from the primary instance's name (var.name)."
    }
  }
}
