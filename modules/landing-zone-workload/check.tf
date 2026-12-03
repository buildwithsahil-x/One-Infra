locals {
  adopted_noncompliant = var.adopted == null ? [] : concat(
    [
      for env in var.environments :
      "${var.app_name}/${env}: project_id '${local.project_ids[env]}' does not match standard '${local.expected_project_ids[env]}' (owner: ${var.adopted.owner})"
      if local.project_ids[env] != local.expected_project_ids[env]
    ],
    [
      for env in var.environments :
      "${var.app_name}/${env}: project display name '${local.project_names[env]}' does not match project_id '${local.project_ids[env]}' (owner: ${var.adopted.owner})"
      if local.project_names[env] != local.project_ids[env]
    ],
    [
      for env in var.environments :
      "${var.app_name}/${env}: project has non-standard labels (${join(", ", sort(keys(var.adopted.projects[env].extra_labels)))}) (owner: ${var.adopted.owner})"
      if length(var.adopted.projects[env].extra_labels) > 0
    ],
    !local.gitlab_repo_enabled ? [
      "${var.app_name}: workload GitLab repository and CI service accounts are not enabled yet (gitlab_repo_enabled = false, owner: ${var.adopted.owner})"
    ] : []
  )
}

check "adopted_noncompliant" {
  assert {
    condition     = length(local.adopted_noncompliant) == 0
    error_message = "Adopted landing zone has non-compliant settings:\n- ${join("\n- ", local.adopted_noncompliant)}"
  }
}
