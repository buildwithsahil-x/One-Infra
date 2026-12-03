variable "region" {
  type        = string
  description = "Default region for provider configuration. Cloud SQL instances are fixed to europe-west1 in the module today."
  default     = "europe-west1"
}

variable "factory_name" {
  type        = string
  description = "Factory name."
  default     = "cloudsql"
}

variable "target_id" {
  type        = string
  description = "GCP project ID of this state. Set by CI from the <project_id>.tfvars file name; every instance in the file is created in this project."
}

variable "instances" {
  type = map(object({
    name                  = string
    environment           = string
    database_version      = string
    tier                  = string
    availability_type     = string
    disk_size             = number
    disk_autoresize_limit = number
    private_network       = string
    user_labels           = map(string)

    edition            = optional(string, "ENTERPRISE")
    disk_type          = optional(string)
    allocated_ip_range = optional(string)
    databases = optional(map(object({
      name      = string
      charset   = optional(string)
      collation = optional(string)
    })), {})
    users = optional(map(object({
      name                = string
      type                = optional(string, "CLOUD_IAM_SERVICE_ACCOUNT")
      host                = optional(string)
      password_wo_version = optional(number, 1)
    })), {})
    # Omit or leave defaults for IGB baseline alerts. Set *.enabled = false to skip
    # while waiting on roles/monitoring.alertPolicyEditor for the factory SA.
    monitoring = optional(object({
      cpu = optional(object({
        enabled                    = optional(bool)
        warning_threshold_percent  = optional(number)
        critical_threshold_percent = optional(number)
      }))
      memory = optional(object({
        enabled                    = optional(bool)
        warning_threshold_percent  = optional(number)
        critical_threshold_percent = optional(number)
      }))
      disk = optional(object({
        enabled                    = optional(bool)
        warning_threshold_percent  = optional(number)
        critical_threshold_percent = optional(number)
      }))
      connections = optional(object({
        enabled                   = optional(bool)
        max_connections           = optional(number)
        warning_threshold_percent = optional(number)
      }))
    }))
    database_flags                                = optional(map(string), {})
    enable_private_path_for_google_cloud_services = optional(bool)
    location_preference = optional(object({
      zone                   = optional(string)
      secondary_zone         = optional(string)
      follow_gae_application = optional(string)
    }))
    maintenance_window = optional(object({
      day          = optional(number)
      hour         = optional(number)
      update_track = optional(string)
    }))
    deny_maintenance_period = optional(object({
      start_date = string
      end_date   = string
      time       = string
    }))
    read_replica = optional(object({
      name              = string
      tier              = string
      availability_type = optional(string, "ZONAL")
      disk_type         = optional(string)
      disk_size         = optional(number)
      zone              = optional(string)
      failover_target   = optional(bool)
    }))
    iam_members              = optional(list(string), [])
    deletion_protection      = optional(bool, true)
    root_password_wo_version = optional(number, 1)
  }))
  description = "Map of Cloud SQL instances to provision. Each entry targets a consumer GCP project. private_network and allocated_ip_range come from Networking (Shared VPC / PSA)."
  default     = {}
}
