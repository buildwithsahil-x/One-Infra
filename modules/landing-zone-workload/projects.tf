locals {
  expected_project_ids = {
    for env in var.environments :
    env => "pj-becfr-${var.app_name}-${env}"
  }

  project_ids = {
    for env in var.environments :
    env => var.adopted != null ? var.adopted.projects[env].project_id : local.expected_project_ids[env]
  }

  project_names = {
    for env in var.environments :
    env => var.adopted != null ? coalesce(var.adopted.projects[env].name, var.adopted.projects[env].project_id) : local.project_ids[env]
  }

  # GCP project IDs max 30 chars - fail early with a clear message on greenfield
  project_id_too_long = var.adopted != null ? [] : [
    for env, id in local.project_ids : id if length(id) > 30
  ]
}

resource "terraform_data" "validate_project_id_length" {
  lifecycle {
    precondition {
      condition     = length(local.project_id_too_long) == 0
      error_message = "Project ID(s) exceed 30 characters: ${join(", ", local.project_id_too_long)}. Shorten app_name or environment."
    }
  }
}

resource "google_project" "env" {
  for_each = local.project_ids

  name            = local.project_names[each.key]
  project_id      = each.value
  folder_id       = trimprefix(var.folder_ids[each.key], "folders/")
  billing_account = var.billing_account
  deletion_policy = var.project_deletion_policy

  # No default VPC: it ships with SSH/RDP open to 0.0.0.0/0, and connectivity
  # is owned by Networking (Shared VPC), not the landing zone.
  auto_create_network = false

  labels = merge(
    var.adopted != null ? var.adopted.projects[each.key].extra_labels : {},
    {
      app_name = var.app_name
      env      = each.key
    },
  )

  depends_on = [terraform_data.validate_project_id_length]
}

resource "google_project_service" "apis" {
  for_each = {
    for pair in setproduct(keys(local.project_ids), var.activate_apis) :
    "${pair[0]}:${pair[1]}" => {
      env = pair[0]
      api = pair[1]
    }
  }

  project            = google_project.env[each.value.env].project_id
  service            = each.value.api
  disable_on_destroy = false
}
