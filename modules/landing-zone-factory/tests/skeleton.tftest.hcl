mock_provider "google" {}
mock_provider "gitlab" {
  mock_data "gitlab_group" {
    defaults = { group_id = 42 }
  }
}

variables {
  factory_name        = "iam"
  gitlab_group_id     = 1922
  gitlab_project_name = "iam-factory"
}

run "single" {
  command = plan
  assert {
    condition     = toset(keys(gitlab_repository_file.skeleton)) == toset([".gitlab-ci.yml", "README.md", "backend.tf", "versions.tf", "providers.tf", "variables.tf", "main.tf", "terraform.tfvars.example"])
    error_message = "single skeleton changed"
  }
  assert {
    condition     = length(gitlab_project_environment.state_group) == 0
    error_message = "no environments expected"
  }
  assert {
    condition     = gitlab_project.factory.archive_on_destroy == true
    error_message = "active factory project should set archive_on_destroy = true"
  }
}

run "state_groups" {
  command = plan
  variables {
    state_groups = {
      projects = {}
      folders  = { deploy_approvers = { groups = ["sec/approvers"] } }
    }
  }
  assert {
    condition     = length(gitlab_repository_file.skeleton) == 14 && contains(keys(gitlab_repository_file.skeleton), "folders/EXAMPLE.tfvars.example")
    error_message = "state group skeleton wrong: ${jsonencode(keys(gitlab_repository_file.skeleton))}"
  }
  assert {
    condition     = strcontains(gitlab_repository_file.skeleton[".gitlab-ci.yml"].content, "state_groups: \"folders projects\"")
    error_message = "ci: ${gitlab_repository_file.skeleton[".gitlab-ci.yml"].content}"
  }
  assert {
    condition     = length(gitlab_project_protected_environment.state_group["folders"].approval_rules) == 1 && length(gitlab_project_protected_environment.state_group["projects"].approval_rules) == 0
    error_message = "approval rules wrong"
  }
  assert {
    condition     = gitlab_project.factory.ci_forward_deployment_enabled == false
    error_message = "forward deployment should be off"
  }
}

run "old_pipeline_rejected" {
  command = plan
  variables {
    pipeline_include_ref = "v0.4.0"
    state_groups         = { projects = {} }
  }
  expect_failures = [gitlab_project.factory]
}

run "bad_group_name" {
  command = plan
  variables {
    state_groups = { modules = {} }
  }
  expect_failures = [var.state_groups]
}
