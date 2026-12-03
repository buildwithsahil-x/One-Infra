# Request schema

Defines the Cloud SQL service requests offered in the service catalog and how
each answer maps onto this factory's tfvars. The catalog forms are built from
these files; when a form and a schema disagree, the schema wins.

One file per major version (`cloud-sql.v1.yaml`). Breaking changes (renamed
fields, new mapping) get a new version so requests made with an older form can
still be read.

## Format

| Key | Meaning |
|-----|---------|
| `target` | Which tfvars file, map and map key a request writes to |
| `size_table` | Size choices per environment and their Cloud SQL tier |
| `field_groups` | Fields reused by several items (`use: <group>` or `use: <group>.<field>`) |
| `items` | One entry per catalog item, with its `fields` and `constants` |

Field attributes:

| Attribute | Meaning |
|-----------|---------|
| `key` | Field name in the catalog form |
| `label`, `help` | Text shown on the form |
| `type` | `text`, `paragraph`, `number`, `dropdown`, `checkbox` |
| `choices` | Dropdown values (`value` + `label` when they differ) |
| `visible_to` | `requester` and/or `approver`; empty list = cloud team only |
| `section` | Shown only in the dynamic section of that dropdown value |
| `copies` | The form cannot share a field between sections, so the field exists once per listed `environment` value, with API name `<key>_<value lowercased>` (e.g. `size_prod`) and label `<label> (<value>)`. All copies map to the same tfvars key |
| `maps_to` | Path inside the instance object (`null` = kept on the request only) |
| `transform` | Named conversion from `transforms` |
| `pattern`, `min`, `check`, `required_when` | Checks the form cannot express fully; the cloud team verifies them during triage. Terraform validation in the module stays the final check |

## Building the form

1. Create the catalog item with the `title` and `description`.
2. Add fields in order. Automation reads answers by API name, which must be the field's `key` (or copy name) or `cf_<key>`. Fields created through the API get `<key>`; fields added in the catalog UI get `cf_` plus their label in snake_case, so the label must match the key (e.g. "Database permissions" for `database_permissions`). Labels must be unique within an item.
3. Put `copies` fields in the matching dynamic section of the `environment` dropdown, and `section` fields in the section of their dropdown value.
4. Fields with an empty `visible_to` are hidden from requesters and approvers.
5. Set the approval rule for `app_identity_type = password_user` to Security.

Dynamic sections can only be configured in the catalog UI. Once an item has
sections, change it in the UI only: updating its fields through the API
removes the sections.
