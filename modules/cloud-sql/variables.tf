variable "project_id" {
  description = "GCP project ID where the Cloud SQL instance will be created."
  type        = string
}

variable "name" {
  description = <<-EOT
    Name of the Cloud SQL instance, per the IT Cloud naming convention:
    be + db + <env: d=DEV, t=TEST, p=PROD> + <engine: pgsql|mysql> + <2-digit serial>
    e.g. "bedbppgsql40" for a PROD PostgreSQL instance, serial 40.
    Case-insensitive on input; always lowercased before being sent to GCP.
  EOT
  type        = string

  validation {
    condition = can(regex(
      "^bedb${var.environment == "DEV" ? "d" : var.environment == "TEST" ? "t" : "p"}${startswith(var.database_version, "MYSQL") ? "mysql" : "pgsql"}[0-9]{2}$",
      lower(var.name)
    ))
    error_message = "name must follow the IT Cloud naming convention: \"bedb\" + <env: d/t/p, matching var.environment> + <engine: pgsql/mysql, matching var.database_version> + <2-digit serial>. Example for PROD Postgres: bedbppgsql40."
  }
}

variable "environment" {
  description = "Environment the instance is deployed for. Drives availability, backup and PITR defaults."
  type        = string

  validation {
    condition     = contains(["DEV", "TEST", "PROD"], var.environment)
    error_message = "environment must be one of: DEV, TEST, PROD."
  }
}

variable "database_version" {
  description = "Database engine and version. Restricted to the IGB-approved allowed list."
  type        = string

  validation {
    condition     = contains(["POSTGRES_14", "POSTGRES_15", "MYSQL_8_0"], var.database_version)
    error_message = "database_version must be one of: POSTGRES_14, POSTGRES_15, MYSQL_8_0."
  }
}

variable "tier" {
  description = "Machine tier/sizing for the instance (e.g. db-f1-micro, db-g1-small, db-custom-2-8192)."
  type        = string
}

variable "edition" {
  description = "Cloud SQL edition."
  type        = string
  default     = "ENTERPRISE"

  validation {
    condition     = contains(["ENTERPRISE", "ENTERPRISE_PLUS"], var.edition)
    error_message = "edition must be one of: ENTERPRISE, ENTERPRISE_PLUS."
  }
}

variable "availability_type" {
  description = "ZONAL or REGIONAL. DEV/TEST are enforced to ZONAL to avoid the 2x cost multiplier."
  type        = string

  validation {
    condition     = contains(["ZONAL", "REGIONAL"], var.availability_type)
    error_message = "availability_type must be one of: ZONAL, REGIONAL."
  }
}

variable "disk_type" {
  description = "Disk type for the instance. Leave null to use the IGB-suggested default (PD_HDD for DEV/TEST, PD_SSD for PROD)."
  type        = string
  default     = null

  validation {
    condition     = var.disk_type == null ? true : contains(["PD_SSD", "PD_HDD"], var.disk_type)
    error_message = "disk_type must be one of: PD_SSD, PD_HDD."
  }
}

variable "disk_size" {
  description = "Initial disk size in GB. Minimum 10GB for SSD, 20GB for HDD."
  type        = number
}

variable "disk_autoresize_limit" {
  description = "Maximum disk size in GB the instance is allowed to auto-resize to. Mandatory to prevent runaway storage costs."
  type        = number
}

variable "deletion_protection" {
  description = "Terraform and GCP deletion protection on the primary (and replica when present). Default true. Set false only to allow a planned destroy (e.g. tear down a smoke instance)."
  type        = bool
  default     = true
}

variable "private_network" {
  description = "Self-link of the Shared VPC network to attach the instance to (provided by the Networking team). Public IP is not supported by this module."
  type        = string
}

variable "user_labels" {
  description = <<-EOT
    Extra resource labels. Must include app_name (FinOps; same key and value as
    the landing zone project label). The module always adds
    env = lower(environment) (dev/test/prod) on the instance, replica, secrets,
    and alert policies; do not set env here (it is overwritten).
  EOT
  type        = map(string)

  validation {
    condition     = contains(keys(var.user_labels), "app_name")
    error_message = "user_labels must include an \"app_name\" key."
  }

  validation {
    condition     = !contains(keys(var.user_labels), "app_id")
    error_message = "Use app_name instead of app_id: label keys are app_name and env across One Infra."
  }
}

variable "iam_members" {
  description = <<-EOT
    IAM members (e.g. "group:dba-team@carrefour.com", "user:x@carrefour.com")
    granted project-level Cloud SQL IAM access. Every member listed here gets
    exactly the roles permitted for this instance's environment per
    IGB-DEC-001 (see local.iam_roles in iam.tf) - no other roles can be
    granted through this module. No basic roles or Cloud SQL Admin are ever
    granted, in any environment. Only "user:" and "group:" members are
    accepted.
  EOT
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for m in var.iam_members : can(regex("^(user|group):", m))])
    error_message = "iam_members entries must be \"user:<email>\" or \"group:<email>\"."
  }

  validation {
    condition     = var.manage_project_iam || length(var.iam_members) == 0
    error_message = "iam_members is set but manage_project_iam = false, so no roles would be granted. Leave iam_members empty and grant access outside this module."
  }
}

variable "manage_project_iam" {
  description = <<-EOT
    Whether this module grants project-level IAM roles. When true (default), it
    grants the environment's Cloud SQL roles to var.iam_members and the login roles
    (roles/cloudsql.instanceUser, roles/cloudsql.client) to CLOUD_IAM_SERVICE_ACCOUNT
    users. When false, it creates no google_project_iam_member at all, so the caller
    does not need Project IAM Admin; database users and the IAM authentication flag
    are still created, and the login roles must be granted outside this module.
  EOT
  type        = bool
  default     = true
}

variable "notification_channels" {
  description = "Existing Cloud Monitoring notification channel IDs (e.g. \"projects/<project>/notificationChannels/<id>\") to attach to every alert policy this module creates. This module does not create notification channels itself - they must already exist."
  type        = list(string)
  default     = []
}

variable "monitoring" {
  description = <<-EOT
    Alerting thresholds for the mandatory observability KPIs (IGB-DEC-001).
    Defaults match the IGB baseline (warning 80%, critical 90%), but the doc
    explicitly treats these as a starting point, not a fixed rule: "values
    can start with baseline and can be modified later based on behaviour
    resource" and "actual values and if warnings are required depend on use
    case database." Every threshold, and whether a given alert exists at
    all, is overridable per instance.
    connections is disabled by default: computing "80% of max_connections"
    requires max_connections, which this module cannot infer - set it
    explicitly to enable that alert.
  EOT
  type = object({
    cpu = optional(object({
      enabled                    = optional(bool, true)
      warning_threshold_percent  = optional(number, 80)
      critical_threshold_percent = optional(number, 90)
    }), {})
    memory = optional(object({
      enabled                    = optional(bool, true)
      warning_threshold_percent  = optional(number, 80)
      critical_threshold_percent = optional(number, 90)
    }), {})
    disk = optional(object({
      enabled                    = optional(bool, true)
      warning_threshold_percent  = optional(number, 80)
      critical_threshold_percent = optional(number, 90)
    }), {})
    connections = optional(object({
      enabled                   = optional(bool, false)
      max_connections           = optional(number)
      warning_threshold_percent = optional(number, 80)
    }), {})
  })
  default = {}
}

variable "users" {
  description = <<-EOT
    Database users to create on the instance, keyed by an arbitrary map key.
    type defaults to CLOUD_IAM_SERVICE_ACCOUNT (IAM/Workload Identity is the IGB-preferred
    authentication method); set type = "BUILT_IN" only as an approved exception.
    For CLOUD_IAM_SERVICE_ACCOUNT, name is the service account email (the module
    derives the engine-specific database username), and the module enables IAM
    database authentication and grants roles/cloudsql.instanceUser and
    roles/cloudsql.client to that service account, limited to this instance.
    For CLOUD_IAM_USER, name is the user email; login roles are not granted here.
    BUILT_IN passwords are auto-generated (same as the root/superuser) unless overridden
    via var.user_passwords_wo. Rotate by bumping var.user_passwords_wo_version for that key.
    host is only valid for MySQL instances; leave null for PostgreSQL.
  EOT
  type = map(object({
    name = string
    type = optional(string, "CLOUD_IAM_SERVICE_ACCOUNT")
    host = optional(string)
    password_policy = optional(object({
      allowed_failed_attempts      = optional(number)
      enable_failed_attempts_check = optional(bool)
      enable_password_verification = optional(bool)
      password_expiration_duration = optional(string)
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for k, v in var.users : contains(["BUILT_IN", "CLOUD_IAM_USER", "CLOUD_IAM_SERVICE_ACCOUNT"], v.type)])
    error_message = "users[*].type must be one of: BUILT_IN, CLOUD_IAM_USER, CLOUD_IAM_SERVICE_ACCOUNT."
  }

  validation {
    condition     = alltrue([for k, v in var.users : v.type == "BUILT_IN" || strcontains(v.name, "@")])
    error_message = "users[*].name must be an email address for CLOUD_IAM_USER and CLOUD_IAM_SERVICE_ACCOUNT users."
  }
}

variable "user_passwords_wo" {
  description = "Optional write-only password overrides for BUILT_IN users, keyed to match var.users. When a key is omitted, the module auto-generates a password (same rules as the root/superuser). Never persisted to Terraform state. Ignored for IAM user types."
  type        = map(string)
  ephemeral   = true
  default     = {}
}

variable "user_passwords_wo_version" {
  description = "Version marker per BUILT_IN user. Bump the number to rotate that user's password (regenerated or re-sent override) and its Secret Manager entry."
  type        = map(number)
  default     = {}
}

variable "root_password_wo_version" {
  description = "Version marker for the auto-generated root/superuser password. Bump this from the calling repo to rotate the root password and its Secret Manager entry together, without requiring a change to this module itself."
  type        = number
  default     = 1
}

variable "databases" {
  description = <<-EOT
    Databases to create on the instance, keyed by an arbitrary map key.
    For PostgreSQL, the provider only supports charset = "UTF8" and
    collation = "en_US.UTF8" at creation time (enforced via precondition).
    deletion_policy is not exposed here: it is derived from environment
    (DELETE for DEV/TEST, ABANDON for PROD) per the IGB decision.
  EOT
  type = map(object({
    name      = string
    charset   = optional(string)
    collation = optional(string)
  }))
  default = {}
}

# ---------------------------------------------------------------------------
# OPEN fields per the IGB doc ("ANY - No opinionated value"): free-form,
# consumer-controlled, no IGB allow-list or env-specific default. All optional
# (default null / empty) so omitting them leaves the Cloud SQL API default in
# place. auto_upgrade_enabled and data_api_access from the doc are not wired
# here: neither exists as an argument anywhere in the google provider schema.
# ---------------------------------------------------------------------------

variable "activation_policy" {
  description = "Instance activation policy (e.g. ALWAYS, NEVER)."
  type        = string
  default     = null
}

variable "collation" {
  description = "Default instance-level collation (settings.collation) - distinct from per-database collation in var.databases."
  type        = string
  default     = null
}

variable "connector_enforcement" {
  description = "Whether to require connections through the Cloud SQL connector/Auth Proxy."
  type        = string
  default     = null
}

variable "enable_google_ml_integration" {
  description = "Enable Vertex AI integration for this instance."
  type        = bool
  default     = null
}

variable "enable_dataplex_integration" {
  description = "Enable Dataplex integration for this instance."
  type        = bool
  default     = null
}

variable "pricing_plan" {
  description = "Pricing plan for the instance (PER_USE or PACKAGE)."
  type        = string
  default     = null
}

variable "time_zone" {
  description = "Instance time zone. Only meaningful for SQL Server, which is outside this module's supported engines."
  type        = string
  default     = null
}

variable "transaction_log_retention_days" {
  description = "Days of transaction logs retained for point-in-time restore (1-7, or 1-35 for PostgreSQL Enterprise Plus)."
  type        = number
  default     = null
}

variable "database_flags" {
  description = "Engine-specific database flags as name = value pairs (e.g. { log_connections = \"on\" })."
  type        = map(string)
  default     = {}
}

variable "allocated_ip_range" {
  description = "Name of the allocated IP range for Private Service Access. Managed by the Networking team."
  type        = string
  default     = null
}

variable "enable_private_path_for_google_cloud_services" {
  description = "Enable private path for Google Cloud services (e.g. BigQuery federated queries) without a public IP."
  type        = bool
  default     = null
}

variable "psc_config" {
  description = "Private Service Connect configuration. Networking team handles the underlying PSC/VPC peering setup."
  type = object({
    psc_enabled               = optional(bool)
    allowed_consumer_projects = optional(list(string))
    network_attachment_uri    = optional(string)
  })
  default = null
}

variable "location_preference" {
  description = "Preferred primary zone and failover (secondary) zone within the instance's region."
  type = object({
    zone                   = optional(string)
    secondary_zone         = optional(string)
    follow_gae_application = optional(string)
  })
  default = null
}

variable "maintenance_window" {
  description = "Preferred maintenance day/hour and update track (canary/stable/week5)."
  type = object({
    day          = optional(number)
    hour         = optional(number)
    update_track = optional(string)
  })
  default = null
}

variable "deny_maintenance_period" {
  description = "Date range during which maintenance is denied (e.g. a PROD freeze period)."
  type = object({
    start_date = string
    end_date   = string
    time       = string
  })
  default = null
}

variable "insights_config" {
  description = "Query Insights configuration."
  type = object({
    query_insights_enabled  = optional(bool)
    query_plans_per_minute  = optional(number)
    query_string_length     = optional(number)
    record_application_tags = optional(bool)
    record_client_address   = optional(bool)
  })
  default = null
}

variable "password_validation_policy" {
  description = "Built-in user password complexity policy. enable_password_policy is required if this is set at all."
  type = object({
    enable_password_policy      = bool
    complexity                  = optional(string)
    disallow_username_substring = optional(bool)
    min_length                  = optional(number)
    password_change_interval    = optional(string)
    reuse_interval              = optional(number)
  })
  default = null
}

variable "advanced_machine_features" {
  description = "Advanced machine configuration (threads per physical core: 1 or 2)."
  type = object({
    threads_per_core = optional(number)
  })
  default = null
}

variable "clone" {
  description = "Create this instance as a clone of another instance instead of a fresh instance. Mutually exclusive with var.restore_backup_context."
  type = object({
    source_instance_name = string
    point_in_time        = optional(string)
    preferred_zone       = optional(string)
    allocated_ip_range   = optional(string)
    database_names       = optional(list(string))
  })
  default = null
}

variable "maintenance_version" {
  description = "Pin the instance to a specific maintenance/patch version instead of the current default. Leave null to let GCP manage it."
  type        = string
  default     = null
}

variable "restore_backup_context" {
  description = "Restore this instance from a specific backup run instead of creating a fresh instance. Mutually exclusive with var.clone."
  type = object({
    backup_run_id = number
    instance_id   = optional(string)
    project       = optional(string)
  })
  default = null
}

variable "read_replica" {
  description = <<-EOT
    Optional single read replica of the primary instance. Not required for DEV/TEST;
    HA-dependent for PROD, per the IGB decision. Leave null to skip creating a replica.
    Requires the primary to have automated backups enabled (i.e. environment != DEV),
    and, for MySQL, binary logging enabled (i.e. environment == PROD).
    failover_target only applies to MySQL (unsupported for PostgreSQL).
  EOT
  type = object({
    name              = string
    tier              = string
    availability_type = optional(string, "ZONAL")
    disk_type         = optional(string)
    disk_size         = optional(number)
    zone              = optional(string)
    failover_target   = optional(bool)
  })
  default = null

  validation {
    condition = var.read_replica == null ? true : can(regex(
      "^bedb${var.environment == "DEV" ? "d" : var.environment == "TEST" ? "t" : "p"}${startswith(var.database_version, "MYSQL") ? "mysql" : "pgsql"}[0-9]{2}$",
      lower(var.read_replica.name)
    ))
    error_message = "read_replica.name must follow the same IT Cloud naming convention as the primary instance (see var.name), just with a different serial number."
  }
}
