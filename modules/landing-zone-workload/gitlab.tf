locals {
  gitlab_repo_enabled = var.adopted == null ? true : var.adopted.gitlab_repo_enabled
  pipeline_project    = "other/technology-and-operations-cloud/one-infra/pipelines/terraform-workload-pipeline"

  # username => access_level for direct project memberships
  gitlab_members_by_username = local.gitlab_repo_enabled ? merge([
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
  ]...) : {}

  directories_skeleton_files = merge(
    {
      ".gitlab-ci.yml" = templatefile("${path.module}/templates/workload-gitlab-ci.yml.tftpl", {
        pipeline_project = local.pipeline_project
        pipeline_ref     = coalesce(var.pipeline_include_ref, "v0.4.0")
        environments     = var.environments
      })
      "README.md" = templatefile("${path.module}/templates/workload-README.md.tftpl", {
        app_name    = var.app_name
        project_ids = local.project_ids
      })
    },
    merge([
      for env, project_id in local.project_ids : {
        "envs/${env}/backend.tf"   = file("${path.module}/templates/env/backend.tf")
        "envs/${env}/versions.tf"  = file("${path.module}/templates/env/versions.tf")
        "envs/${env}/providers.tf" = file("${path.module}/templates/env/providers.tf")
        "envs/${env}/variables.tf" = templatefile("${path.module}/templates/env/variables.tf.tftpl", {
          project_id  = project_id
          app_name    = var.app_name
          environment = env
        })
        "envs/${env}/main.tf" = templatefile("${path.module}/templates/env/main.tf.tftpl", {
          app_name    = var.app_name
          environment = env
          project_id  = project_id
        })
      }
    ]...)
  )

  branches_skeleton_files = merge(
    {
      ".gitlab-ci.yml" = templatefile("${path.module}/templates/workload-gitlab-ci-branches.yml.tftpl", {
        pipeline_project = local.pipeline_project
        pipeline_ref     = coalesce(var.pipeline_include_ref, "v0.4.0")
        environments     = var.environments
      })
      "README.md" = templatefile("${path.module}/templates/workload-README-branches.md.tftpl", {
        app_name    = var.app_name
        project_ids = local.project_ids
      })
      "backend.tf"   = file("${path.module}/templates/env/backend.tf")
      "versions.tf"  = file("${path.module}/templates/env/versions.tf")
      "providers.tf" = file("${path.module}/templates/env/providers.tf")
      "variables.tf" = file("${path.module}/templates/branch/variables.tf")
      "main.tf"      = file("${path.module}/templates/branch/main.tf")
    },
    {
      for env in var.environments :
      "${env}.tfvars" => templatefile("${path.module}/templates/branch/env.tfvars.tftpl", {
        environment = env
      })
    }
  )

  skeleton_files = var.pipeline_layout == "directories" ? local.directories_skeleton_files : local.branches_skeleton_files

  # Platform-managed files stay in sync with the module on every apply: the CI
  # include (pipeline contract) and the state backend. Everything else (main.tf,
  # variables.tf, providers.tf, versions.tf, *.tfvars, README.md) is written once
  # at bootstrap and then owned by the workload team, so re-stamping never
  # overwrites their code or provider requirements.
  platform_managed_basenames = [".gitlab-ci.yml", "backend.tf"]

  managed_files = local.gitlab_repo_enabled ? {
    for path, content in local.skeleton_files : path => content
    if contains(local.platform_managed_basenames, basename(path))
  } : {}
  seed_files = local.gitlab_repo_enabled ? {
    for path, content in local.skeleton_files : path => content
    if !contains(local.platform_managed_basenames, basename(path))
  } : {}
}

moved {
  from = gitlab_project.workload
  to   = gitlab_project.workload[0]
}

moved {
  from = gitlab_project_variable.wif_pool_provider
  to   = gitlab_project_variable.wif_pool_provider[0]
}

moved {
  from = gitlab_project_variable.wif_pool_audience
  to   = gitlab_project_variable.wif_pool_audience[0]
}

moved {
  from = gitlab_branch_protection.default
  to   = gitlab_branch_protection.default[0]
}

moved {
  from = gitlab_tag_protection.all
  to   = gitlab_tag_protection.all[0]
}

resource "gitlab_project" "workload" {
  count = local.gitlab_repo_enabled ? 1 : 0

  name                   = var.gitlab_project_name
  path                   = var.gitlab_project_name
  namespace_id           = var.gitlab_group_id
  description            = var.gitlab_project_description
  visibility_level       = "private"
  default_branch         = "main"
  initialize_with_readme = false

  # Removing a landing zone archives its repository instead of deleting it.
  archive_on_destroy = true
}

resource "gitlab_repository_file" "skeleton" {
  for_each = local.managed_files

  project        = gitlab_project.workload[0].id
  file_path      = each.key
  content        = each.value
  encoding       = "text"
  branch         = "main"
  commit_message = "chore: bootstrap One Infra workload landing zone skeleton (${var.pipeline_layout})"

  # Ensure files exist on main before environment branches are created.
}

resource "gitlab_repository_file" "seed" {
  for_each = local.seed_files

  project        = gitlab_project.workload[0].id
  file_path      = each.key
  content        = each.value
  encoding       = "text"
  branch         = "main"
  commit_message = "chore: bootstrap One Infra workload landing zone skeleton (${var.pipeline_layout})"

  # Written once; later edits by the workload team are kept.
  lifecycle {
    ignore_changes = [content]
  }
}

resource "gitlab_project_variable" "app_name" {
  count = local.gitlab_repo_enabled && var.pipeline_layout == "branches" ? 1 : 0

  project   = gitlab_project.workload[0].id
  key       = "APP_NAME"
  value     = var.app_name
  protected = false
  masked    = false
}

# Per-env deploy SA emails for CI (directories and branches layouts).
# Pipelines resolve SERVICE_ACCOUNT_<ENV> (e.g. SERVICE_ACCOUNT_DEV) for apply.
# Protected: only exposed to pipelines on protected branches.
resource "gitlab_project_variable" "service_account_env" {
  for_each = local.gitlab_repo_enabled ? google_service_account.deploy : {}

  project   = gitlab_project.workload[0].id
  key       = "SERVICE_ACCOUNT_${upper(replace(each.key, "-", "_"))}"
  value     = each.value.email
  protected = true
  masked    = false
}

# Per-env read-only plan SA emails (PLAN_SERVICE_ACCOUNT_<ENV>), also for merge requests.
resource "gitlab_project_variable" "plan_service_account_env" {
  for_each = local.gitlab_repo_enabled ? google_service_account.plan : {}

  project   = gitlab_project.workload[0].id
  key       = "PLAN_SERVICE_ACCOUNT_${upper(replace(each.key, "-", "_"))}"
  value     = each.value.email
  protected = false
  masked    = false
}

resource "gitlab_project_variable" "wif_pool_provider" {
  count = local.gitlab_repo_enabled ? 1 : 0

  project   = gitlab_project.workload[0].id
  key       = "WIF_POOL_PROVIDER"
  value     = var.wif_pool_provider
  protected = false
  masked    = false
}

resource "gitlab_project_variable" "wif_pool_audience" {
  count = local.gitlab_repo_enabled ? 1 : 0

  project   = gitlab_project.workload[0].id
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

  project      = gitlab_project.workload[0].id
  user_id      = data.gitlab_user.member[each.key].user_id
  access_level = each.value
}

# Long-lived environment branches (same tree as main at bootstrap).
resource "gitlab_branch" "environments" {
  for_each = local.gitlab_repo_enabled && var.pipeline_layout == "branches" ? toset(var.environments) : toset([])

  project = gitlab_project.workload[0].id
  name    = each.value
  ref     = "main"

  depends_on = [gitlab_repository_file.skeleton, gitlab_repository_file.seed]
}

# ---------------------------------------------------------------------------
# Protection: only Maintainers merge or push to the branches that deploy, tags
# are protected (a tag named like a protected branch would get the same WIF
# subject), and each env is a protected GitLab environment for the apply job.

resource "gitlab_branch_protection" "default" {
  count = local.gitlab_repo_enabled ? 1 : 0

  project = gitlab_project.workload[0].id
  branch  = gitlab_project.workload[0].default_branch
  # Premium/Ultimate instance: access levels go through allowed_to_* (the
  # *_access_level arguments are CE-only in the provider).
  allowed_to_push  = [{ access_level = "maintainer" }]
  allowed_to_merge = [{ access_level = "maintainer" }]
  allow_force_push = false

  depends_on = [gitlab_repository_file.skeleton, gitlab_repository_file.seed]
}

resource "gitlab_branch_protection" "environments" {
  for_each = gitlab_branch.environments

  project = gitlab_project.workload[0].id
  branch  = each.value.name
  # Premium/Ultimate instance: access levels go through allowed_to_* (the
  # *_access_level arguments are CE-only in the provider).
  allowed_to_push  = [{ access_level = "maintainer" }]
  allowed_to_merge = [{ access_level = "maintainer" }]
  allow_force_push = false
}

resource "gitlab_tag_protection" "all" {
  count = local.gitlab_repo_enabled ? 1 : 0

  project             = gitlab_project.workload[0].id
  tag                 = "*"
  create_access_level = "maintainer"
}

resource "gitlab_project_environment" "env" {
  for_each = local.gitlab_repo_enabled ? toset(var.environments) : toset([])

  project = gitlab_project.workload[0].id
  name    = each.value
}

locals {
  deploy_approver_usernames = local.gitlab_repo_enabled ? toset(flatten([for _, a in var.deploy_approvers : a.usernames])) : toset([])
  deploy_approver_groups    = local.gitlab_repo_enabled ? toset(flatten([for _, a in var.deploy_approvers : a.groups])) : toset([])
}

data "gitlab_user" "deploy_approver" {
  for_each = local.deploy_approver_usernames

  username = each.value
}

data "gitlab_group" "deploy_approver" {
  for_each = local.deploy_approver_groups

  full_path = each.value
}

resource "gitlab_project_protected_environment" "env" {
  for_each = gitlab_project_environment.env

  project     = gitlab_project.workload[0].id
  environment = each.value.name

  deploy_access_levels_attribute = [{
    access_level = "maintainer"
  }]

  # One rule per approver; GitLab requires every rule to be satisfied.
  approval_rules = concat(
    [
      for username in try(var.deploy_approvers[each.key].usernames, []) : {
        user_id            = data.gitlab_user.deploy_approver[username].user_id
        required_approvals = 1
      }
    ],
    [
      for group in try(var.deploy_approvers[each.key].groups, []) : {
        group_id           = data.gitlab_group.deploy_approver[group].group_id
        required_approvals = 1
      }
    ],
  )
}
