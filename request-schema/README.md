# Request schema

Defines the landing zone service requests offered in the service catalog and
how each answer maps onto this factory's tfvars (`workloads/<app_name>.tfvars`). The
catalog forms are built from these files; when a form and a schema disagree,
the schema wins.

One file per major version (`landing-zone.v1.yaml`). Breaking changes (renamed
fields, new mapping) get a new version so requests made with an older form can
still be read.

Factory landing zones are stamped by the cloud team and have no catalog item.
Decommissioning is requested through the catalog; for PROD the cloud team also
raises a change request before applying it.

## Format

| Key | Meaning |
|-----|---------|
| `target` | Which tfvars file, map and map key a request writes to |
| `transforms` | Named conversions from form answers to tfvars values |
| `field_groups` | Fields reused by several items (`use: <group>` or `use: <group>.<field>`) |
| `items` | One entry per catalog item, with its `fields` and `constants` |

Field attributes:

| Attribute | Meaning |
|-----------|---------|
| `key` | Field name in the catalog form |
| `label`, `help` | Text shown on the form. Help is at most 255 characters and must not contain angle brackets (the form drops them as HTML); write placeholders as `{app}` |
| `type` | `text`, `paragraph`, `number`, `dropdown`, `checkbox` |
| `choices` | Dropdown values (`value` + `label` when they differ) |
| `visible_to` | `requester` and/or `approver`; empty list = cloud team only |
| `maps_to` | Key inside the landing zone object (`null` = kept on the request only) |
| `transform` | Named conversion from `transforms` |
| `pattern`, `min`, `check` | Checks the form cannot express fully; the cloud team verifies them during triage. Terraform validation in the module stays the final check |

## Building the form

1. Create the catalog item with the `title` and `description`.
2. Add fields in order. Automation reads answers by API name, which must be the field's `key` or `cf_<key>`. Fields created through the API get `<key>`; fields added in the catalog UI get `cf_` plus their label in snake_case, so the label must match the key. Labels must be unique within an item.
3. Fields with an empty `visible_to` are hidden from requesters and approvers.

These items have no dynamic sections, so they can be created and updated
through the API.
