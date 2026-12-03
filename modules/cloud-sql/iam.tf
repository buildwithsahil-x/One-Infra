locals {
  # Predefined Cloud SQL IAM roles permitted per environment, per IGB-DEC-001.
  # Hardcoded (not consumer-configurable) so "only these roles, nothing else"
  # is guaranteed by construction - there is no variable through which a
  # consumer could add roles/cloudsql.admin or a basic role (owner/editor/viewer).
  #
  # NOTE: the source doc lists "Cloud SQL Schema Client" for DEV. No such role
  # exists in GCP (verified against Google's own Cloud SQL IAM docs for both
  # MySQL and PostgreSQL). Mapped here to roles/cloudsql.client (Cloud SQL
  # Client) as the closest real role - confirm this mapping with IGB.
  iam_roles = {
    DEV = [
      "roles/cloudsql.viewer",
      "roles/cloudsql.schemaViewer",
      "roles/cloudsql.client", # doc: "Cloud SQL Schema Client" - inferred mapping, confirm with IGB
      "roles/cloudsql.studioUser",
    ]
    TEST = [
      "roles/cloudsql.viewer",
      "roles/cloudsql.schemaViewer",
    ]
    PROD = [
      "roles/cloudsql.viewer",
      "roles/cloudsql.schemaViewer",
    ]
  }

  # Cross product of this env's permitted roles x the supplied members.
  iam_bindings = {
    for pair in setproduct(local.iam_roles[var.environment], var.iam_members) :
    "${pair[0]}|${pair[1]}" => { role = pair[0], member = pair[1] }
  }
}

# Both resources in this file are skipped entirely when var.manage_project_iam is
# false, so callers without Project IAM Admin can still use the module.
resource "google_project_iam_member" "access" {
  for_each = var.manage_project_iam ? local.iam_bindings : {}

  project = var.project_id
  role    = each.value.role
  member  = each.value.member
}

# Login rights for IAM service account database users. Scoped by IAM condition
# to this instance (and its replica), so other instances in the project are not
# reachable and destroying one instance never removes another instance's access.
locals {
  iam_db_login_roles = ["roles/cloudsql.instanceUser", "roles/cloudsql.client"]

  iam_db_instance_names = compact([
    lower(var.name),
    var.read_replica != null ? lower(var.read_replica.name) : "",
  ])

  iam_db_login_bindings = {
    for pair in setproduct(keys(local.iam_sa_users), local.iam_db_login_roles) :
    "${pair[0]}|${pair[1]}" => {
      role   = pair[1]
      member = "serviceAccount:${local.iam_sa_users[pair[0]].email}"
    }
  }
}

resource "google_project_iam_member" "iam_db_login" {
  for_each = var.manage_project_iam ? local.iam_db_login_bindings : {}

  project = var.project_id
  role    = each.value.role
  member  = each.value.member

  condition {
    title       = "cloudsql-${lower(var.name)}"
    description = "Database login limited to Cloud SQL instance ${lower(var.name)}"
    expression = join(" || ", [
      for n in local.iam_db_instance_names : "resource.name == \"projects/${var.project_id}/instances/${n}\""
    ])
  }
}
