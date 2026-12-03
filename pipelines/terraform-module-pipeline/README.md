# Terraform module pipeline

Versioned GitLab CI include for One Infra **module** repositories.

## Usage

```yaml
include:
  - project: "other/technology-and-operations-cloud/one-infra/pipelines/terraform-module-pipeline"
    file: "/terraform-module-pipeline.yml"
    ref: "v0.1.0" # pin to a SemVer tag
```

## Behavior

- `fmt` / `validate` on merge requests and default branch
- On SemVer tags (`vX.Y.Z`): optional Module Registry publish job (requires GitLab Module Registry)

## Versioning

Tag this repo (`v0.1.0`, …) and pin `ref:` in consumers.
