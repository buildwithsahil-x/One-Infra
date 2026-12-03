# Landing Zone - Factory (IT Cloud)

Factory landing zones do not create GCP projects. They create:

- GitLab factory repository + root skeleton (bootstrap)
- Two CI service accounts in the **master** project: `sa-one-infra-<factory_name>-fty` (deploy, CI variable `SERVICE_ACCOUNT`, protected) and `sa-one-infra-<factory_name>-pln` (read-only plan, CI variable `PLAN_SERVICE_ACCOUNT`)
- WIF bindings (shared pool; disable with `enable_wif_bindings = false`): the plan SA for any pipeline of the stamped GitLab project, the deploy SA only for the protected default branch (`subject/<gitlab project id>::main`)
- Branch protection on the default branch (Maintainers push/merge, no force push) and protection of all tags

Security grants the factory SA the org/folder roles the factory needs, and the plan SA the read-only equivalents. The factory repo must pin `terraform-factory-pipeline` v0.4.0 or later so plan jobs use `PLAN_SERVICE_ACCOUNT` (v0.5.0 or later with state groups).

### Rolling out to an existing factory repo

1. Bump the factory repo's `terraform-factory-pipeline` include to v0.4.0 or later (plan falls back to `SERVICE_ACCOUNT` until the plan SA exists).
2. Apply the landing-zone factory with this module version (creates the plan SA, protects `SERVICE_ACCOUNT`, rebinds WIF).
3. Security grants read-only roles to the plan SA. Until then, merge request plans fail on missing permissions.

## Skeleton ownership (bootstrap only)

The module creates skeleton files on first stamp, then **ignores content drift** forever. House teams update `.gitlab-ci.yml`, layout, and product Terraform themselves in GitLab. The LZ factory does not refresh stamped repos.

Ongoing module ownership: GitLab project, CI variables, factory SA, WIF, memberships.

## State layout (`state_groups`)

| `state_groups` | When to use | Skeleton |
|----------------|-------------|----------|
| `{}` (default) | Control-plane style / folder-scoped factories (org policy, ...) | One root, `terraform.tfvars`, GitLab state `default` |
| One or more groups | Factories with many targets (projects, folders, ...) | One root per group directory + `<group>/<id>.tfvars` per target; parent CI plans only changed targets |

A state group is a top-level directory with its own Terraform root. Every `<group>/<id>.tfvars` in it is one target:

- File name = target ID, passed to the root as `var.target_id` (not repeated inside the file)
- GitLab state and CI job prefix: `<group>-<id>`
- One protected GitLab environment per group; the apply job of every target in the group deploys to it

```hcl
state_groups = {
  projects = {}
  folders = {
    # Every listed user must approve; one approval per listed GitLab group.
    deploy_approvers = { groups = ["path/to/approver-group"] }
  }
}
```

Needs `terraform-factory-pipeline` v0.5.0 or later. With state groups, the module also turns off GitLab's "prevent outdated deployment jobs" on the project: targets share one environment per group, and an older pipeline's apply for one target must stay usable after another target was applied (Terraform rejects stale plans itself).

Deleting a `.tfvars` file does not destroy its resources. Empty the file and apply first, then delete it.

Set `state_groups` before the first stamp (the skeleton is bootstrap-only). Adding a group later: create its directory and root in the factory repo, add it to the `.gitlab-ci.yml` `state_groups` input, and add it to `state_groups` here for its protected environment.

Skeleton checks: `terraform test` (mocked providers, no credentials needed).

## Removing a factory

Removing a factory landing zone deletes its CI service accounts, WIF bindings and managed GitLab settings, and archives the GitLab project instead of deleting it (`archive_on_destroy = true`).

## GitLab members

Optional `gitlab_members` grants direct project membership by GitLab username:

```hcl
gitlab_members = {
  developer  = ["alice", "bob"]
  maintainer = ["carol"]
  # guest / planner / reporter / security_manager also supported
}
```
