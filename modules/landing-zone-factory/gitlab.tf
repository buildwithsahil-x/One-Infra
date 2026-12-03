locals {
  pipeline_project = "other/technology-and-operations-cloud/one-infra/pipelines/terraform-factory-pipeline"

  # username => access_level for direct project memberships
  gitlab_members_by_username = merge([
    for access_level, usernames in {
      guest            = var.gitlab_members.guest
      planner          = var.gitlab_members.planner
      reporter         = var.gitlab_members.reporter
      security_manager = var.gitlab_members.security_manager
      developer        = var.gitlab_members.developer
      maintainer       = var.gitlab_members.maintainer
      } : {
      for username in usernames : username => access_level
    }
  ]...)

  skeleton_files_single = {
    ".gitlab-ci.yml" = templatefile("${path.module}/templates/factory-gitlab-ci.yml.tftpl", {
      pipeline_project = local.pipeline_project
      pipeline_ref     = var.pipeline_include_ref
    })
    "README.md" = templatefile("${path.module}/templates/factory-README.md.tftpl", {
      factory_name    = var.factory_name
      service_account = google_service_account.factory.email
      master_project  = var.master_project_id
    })
    "backend.tf"               = file("${path.module}/templates/root/backend.tf")
    "versions.tf"              = file("${path.module}/templates/root/versions.tf")
    "providers.tf"             = file("${path.module}/templates/root/providers.tf")
    "variables.tf"             = templatefile("${path.module}/templates/root/variables.tf.tftpl", { factory_name = var.factory_name })
    "main.tf"                  = templatefile("${path.module}/templates/root/main.tf.tftpl", { factory_name = var.factory_name })
    "terraform.tfvars.example" = templatefile("${path.module}/templates/root/terraform.tfvars.example.tftpl", { factory_name = var.factory_name })
  }

  state_group_names = sort(keys(var.state_groups))

  skeleton_files_state_groups = merge(
    {
      ".gitlab-ci.yml" = templatefile("${path.module}/templates/factory-gitlab-ci-state-groups.yml.tftpl", {
        pipeline_project = local.pipeline_project
        pipeline_ref     = var.pipeline_include_ref
        state_groups     = join(" ", local.state_group_names)
      })
      "README.md" = templatefile("${path.module}/templates/factory-README-state-groups.md.tftpl", {
        factory_name         = var.factory_name
        service_account      = google_service_account.factory.email
        plan_service_account = google_service_account.plan.email
        master_project       = var.master_project_id
        groups               = join(", ", [for g in local.state_group_names : "`${g}/`"])
      })
    },
    [
      for g in local.state_group_names : {
        "${g}/backend.tf"   = file("${path.module}/templates/root/backend.tf")
        "${g}/versions.tf"  = file("${path.module}/templates/root/versions.tf")
        "${g}/providers.tf" = file("${path.module}/templates/root/providers.tf")
        "${g}/variables.tf" = templatefile("${path.module}/templates/root/variables-state-group.tf.tftpl", { factory_name = var.factory_name })
        "${g}/main.tf" = templatefile("${path.module}/templates/root/main-state-group.tf.tftpl", {
          factory_name = var.factory_name
          group        = g
        })
        "${g}/EXAMPLE.tfvars.example" = templatefile("${path.module}/templates/root/state-group.tfvars.example.tftpl", {
          factory_name = var.factory_name
          group        = g
        })
      }
    ]...
  )

  # No state groups: one root + state default. State groups: one root per group
  # directory + one tfvars/state per target.
  skeleton_files = length(var.state_groups) > 0 ? local.skeleton_files_state_groups : local.skeleton_files_single
}

resource "gitlab_project" "factory" {
  name                   = var.gitlab_project_name
  path                   = var.gitlab_project_name
  namespace_id           = var.gitlab_group_id
  description            = var.gitlab_project_description
  visibility_level       = "private"
  default_branch         = "main"
  initialize_with_readme = false

  # Removing a landing zone archives its repository instead of deleting it.
  archive_on_destroy = true

  # State groups share one GitLab environment per group. Keep an older
  # pipeline's apply for one target usable after a newer pipeline applied
  # another target; Terraform itself rejects stale plans.
  ci_forward_deployment_enabled = length(var.state_groups) > 0 ? false : null

  lifecycle {
    precondition {
      condition     = length(var.state_groups) == 0 || !can(regex("^v0\\.[0-4]\\.", var.pipeline_include_ref))
      error_message = "state_groups needs terraform-factory-pipeline v0.5.0 or later (pipeline_include_ref)."
    }
  }
}

# Bootstrap only: create writes template content once. Content updates are ignored
# forever. House teams own day-2 edits (pipeline pin, layout, product Terraform) in GitLab.
resource "gitlab_repository_file" "skeleton" {
  for_each = local.skeleton_files

  project        = gitlab_project.factory.id
  file_path      = each.key
  content        = each.value
  encoding       = "text"
  branch         = "main"
  commit_message = "chore: bootstrap One Infra factory landing zone skeleton"

  # Imported files read back as base64 with no commit message; ignoring encoding
  # keeps an import from planning an update that GitLab rejects.
  lifecycle {
    ignore_changes = [content, commit_message, encoding]
  }
}

# Factory (deploy) SA for apply. Protected: only exposed on protected branches.
resource "gitlab_project_variable" "service_account" {
  project   = gitlab_project.factory.id
  key       = "SERVICE_ACCOUNT"
  value     = google_service_account.factory.email
  protected = true
  masked    = false
}

# Read-only plan SA, also for merge request pipelines.
resource "gitlab_project_variable" "plan_service_account" {
  project   = gitlab_project.factory.id
  key       = "PLAN_SERVICE_ACCOUNT"
  value     = google_service_account.plan.email
  protected = false
  masked    = false
}

resource "gitlab_project_variable" "wif_pool_provider" {
  project   = gitlab_project.factory.id
  key       = "WIF_POOL_PROVIDER"
  value     = var.wif_pool_provider
  protected = false
  masked    = false
}

resource "gitlab_project_variable" "wif_pool_audience" {
  project   = gitlab_project.factory.id
  key       = "WIF_POOL_AUDIENCE"
  value     = var.wif_pool_audience
  protected = false
  masked    = false
}

data "gitlab_user" "member" {
  for_each = local.gitlab_members_by_username

  username = each.key
}

resource "gitlab_project_membership" "member" {
  for_each = local.gitlab_members_by_username

  project      = gitlab_project.factory.id
  user_id      = data.gitlab_user.member[each.key].user_id
  access_level = each.value
}

# Only Maintainers push or merge to the default branch (the only ref that can
# deploy), and tags are protected (a tag named like the default branch would
# get the same WIF subject).
resource "gitlab_branch_protection" "default" {
  project = gitlab_project.factory.id
  branch  = gitlab_project.factory.default_branch
  # Premium/Ultimate instance: access levels go through allowed_to_* (the
  # *_access_level arguments are CE-only in the provider).
  allowed_to_push  = [{ access_level = "maintainer" }]
  allowed_to_merge = [{ access_level = "maintainer" }]
  allow_force_push = false

  depends_on = [gitlab_repository_file.skeleton]
}

resource "gitlab_tag_protection" "all" {
  project             = gitlab_project.factory.id
  tag                 = "*"
  create_access_level = "maintainer"
}

# One protected environment per state group: applies of every target in the
# group deploy to it, so its approval rules cover the whole group.
resource "gitlab_project_environment" "state_group" {
  for_each = var.state_groups

  project = gitlab_project.factory.id
  name    = each.key
}

locals {
  deploy_approver_usernames = toset(flatten([for _, g in var.state_groups : g.deploy_approvers.usernames]))
  deploy_approver_groups    = toset(flatten([for _, g in var.state_groups : g.deploy_approvers.groups]))
}

data "gitlab_user" "deploy_approver" {
  for_each = local.deploy_approver_usernames

  username = each.value
}

data "gitlab_group" "deploy_approver" {
  for_each = local.deploy_approver_groups

  full_path = each.value
}

resource "gitlab_project_protected_environment" "state_group" {
  for_each = gitlab_project_environment.state_group

  project     = gitlab_project.factory.id
  environment = each.value.name

  deploy_access_levels_attribute = [{
    access_level = "maintainer"
  }]

  # One rule per approver; GitLab requires every rule to be satisfied.
  approval_rules = concat(
    [
      for username in var.state_groups[each.key].deploy_approvers.usernames : {
        user_id            = data.gitlab_user.deploy_approver[username].user_id
        required_approvals = 1
      }
    ],
    [
      for group in var.state_groups[each.key].deploy_approvers.groups : {
        group_id           = data.gitlab_group.deploy_approver[group].group_id
        required_approvals = 1
      }
    ],
  )
}

