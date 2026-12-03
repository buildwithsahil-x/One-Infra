# Cloud SQL factory, state group "projects": provisions governed instances into
# one consumer GCP project per state. Module: modules/cloud-sql (IGB-DEC-001).
#
# Planned once per target with -var-file=<project_id>.tfvars,
# -var=target_id=<project_id> and GitLab state projects-<project_id>.

module "instances" {
  source   = "git::https://carrefour-be.gitlab.host/other/technology-and-operations-cloud/one-infra/modules/cloud-sql.git?ref=v0.2.0"
  for_each = var.instances

  project_id            = var.target_id
  name                  = each.value.name
  environment           = each.value.environment
  database_version      = each.value.database_version
  tier                  = each.value.tier
  edition               = try(each.value.edition, "ENTERPRISE")
  availability_type     = each.value.availability_type
  disk_type             = try(each.value.disk_type, null)
  disk_size             = each.value.disk_size
  disk_autoresize_limit = each.value.disk_autoresize_limit
  private_network       = each.value.private_network
  allocated_ip_range    = try(each.value.allocated_ip_range, null)
  user_labels           = each.value.user_labels
  databases             = try(each.value.databases, {})
  users                 = try(each.value.users, {})
  iam_members           = try(each.value.iam_members, [])
  deletion_protection   = try(each.value.deletion_protection, true)
  read_replica          = try(each.value.read_replica, null)

  # Rotation only; passwords for BUILT_IN users are generated inside the module.
  user_passwords_wo_version = {
    for user_key, user in try(each.value.users, {}) :
    user_key => try(user.password_wo_version, 1)
    if try(user.type, "CLOUD_IAM_SERVICE_ACCOUNT") == "BUILT_IN"
  }

  # Optional IGB "open" fields: pass through when set in tfvars.
  # Build a typed object (plain {} / null clash with the module object type).
  monitoring = {
    cpu         = try(each.value.monitoring.cpu, {})
    memory      = try(each.value.monitoring.memory, {})
    disk        = try(each.value.monitoring.disk, {})
    connections = try(each.value.monitoring.connections, {})
  }
  database_flags                                = try(each.value.database_flags, {})
  enable_private_path_for_google_cloud_services = try(each.value.enable_private_path_for_google_cloud_services, null)
  location_preference                           = try(each.value.location_preference, null)
  maintenance_window                            = try(each.value.maintenance_window, null)
  deny_maintenance_period                       = try(each.value.deny_maintenance_period, null)
  root_password_wo_version                      = try(each.value.root_password_wo_version, 1)
}
