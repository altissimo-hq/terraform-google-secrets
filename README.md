# Altissimo - Google Secret Manager Secrets (Terraform Module)

[![Validate](https://github.com/altissimo-hq/terraform-google-secrets/actions/workflows/validate.yaml/badge.svg)](https://github.com/altissimo-hq/terraform-google-secrets/actions/workflows/validate.yaml)
[![Terraform Registry](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fregistry.terraform.io%2Fv1%2Fmodules%2Faltissimo-hq%2Fsecrets%2Fgoogle&query=%24.version&label=Terraform%20Registry&prefix=v&logo=terraform&logoColor=white&color=7B42BC)](https://registry.terraform.io/modules/altissimo-hq/secrets/google/latest)
[![Downloads](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fregistry.terraform.io%2Fv1%2Fmodules%2Faltissimo-hq%2Fsecrets%2Fgoogle&query=%24.downloads&label=downloads&color=blue)](https://registry.terraform.io/modules/altissimo-hq/secrets/google/latest)
[![Terraform >=1.11](https://img.shields.io/badge/Terraform-%3E%3D1.11-844FBA?logo=terraform&logoColor=white)](https://github.com/altissimo-hq/terraform-google-secrets/blob/main/versions.tf)
[![Google Provider >=7.0](https://img.shields.io/badge/google-%3E%3D7.0-4285F4?logo=googlecloud&logoColor=white)](https://registry.terraform.io/providers/hashicorp/google/latest)
[![Random Provider >=3.7.1](https://img.shields.io/badge/random-%3E%3D3.7.1-5C4EE5?logo=hashicorp&logoColor=white)](https://registry.terraform.io/providers/hashicorp/random/latest)
[![Agent Skill](https://img.shields.io/badge/Agent_Skill-altissimo--hq%2Fagent--skills-0A7EA4)](https://github.com/altissimo-hq/agent-skills)
[![License](https://img.shields.io/github/license/altissimo-hq/terraform-google-secrets)](https://github.com/altissimo-hq/terraform-google-secrets/blob/main/LICENSE)

Manages a project's Google Cloud Secret Manager secrets, per-secret IAM bindings,
optional secret versions (standard, write-only, or auto-generated passwords), and
optional unmanaged-secret drift detection.

Published on the Terraform Registry as [`altissimo-hq/secrets/google`](https://registry.terraform.io/modules/altissimo-hq/secrets/google).

## Usage

```hcl
module "secrets" {
  source  = "altissimo-hq/secrets/google"
  version = "~> 1.0"

  project = module.project.services["secretmanager.googleapis.com"].project

  default_labels = {
    env = var.env
  }

  default_accessors = [
    module.project.service_accounts["app"].member,
  ]

  secrets = {
    # 1. Container-only secret (default: add versions out-of-band via gcloud)
    "stripe-api-key" = {
      labels = {
        service = "stripe"
        type    = "api-key"
      }
      accessors = [
        module.project.service_accounts["billing-worker"].member,
      ]
    }

    # 2. Ephemeral generated password (never enters Terraform state; bump wo_version to rotate)
    "django-secret-key" = {
      labels = {
        service = "django"
        type    = "secret-key"
      }
      generate_password = {
        length           = 50
        special          = true
        override_special = "!@#$%^&*(-_=+)"
        wo_version       = 1
      }
    }

    # 3. State-tracked generated password (available via module.secrets.generated_passwords["db-password"])
    "db-password" = {
      generate_password = {
        length  = 32
        special = false
      }
    }

    # 4. External write-only payload (never enters Terraform state)
    "service-account-key" = {
      is_base64  = true
      wo_version = 1
      iam = {
        "roles/secretmanager.viewer" = ["group:engineering@example.com"]
      }
    }
  }

  secret_values_wo = {
    "service-account-key" = google_service_account_key.worker.private_key
  }

  list_unmanaged_secrets = true
}
```

## Things to know

* **IAM is authoritative per `(secret, role)` by default (`authoritative_iam = true`).**
  Each managed `(secret, role)` pair uses `google_secret_manager_secret_iam_binding`,
  which removes members added outside Terraform on that role. Set
  `authoritative_iam = false` to grant additive `google_secret_manager_secret_iam_member`
  bindings instead.
* **Secrets are container-only by default.** Omitting `generate_password`, `wo_version`,
  and `secret_values` creates only the `google_secret_manager_secret` container so
  third-party credentials can be added out-of-band with `gcloud secrets versions add`
  and never enter Terraform state.
* **Keep payloads out of state with write-only versions.** Pass `wo_version` on a secret
  (paired with `secret_values_wo`) or `generate_password.wo_version` (for an ephemeral
  `random_password`) to use `secret_data_wo`. Increment `wo_version` to rotate.
  Requires Terraform `>= 1.11`, `hashicorp/google >= 7.0`, and `hashicorp/random >= 3.7.1`.
* **Zero-downtime version updates.** Managed `google_secret_manager_secret_version`
  resources set `lifecycle { create_before_destroy = true }` so rotating a value creates
  the new version before disabling or destroying the previous one.
* **Unmanaged secret detection is opt-in.** Set `list_unmanaged_secrets = true` to query
  `data.google_secret_manager_secrets` and populate `output.unmanaged_secrets` (optionally
  narrowed with `unmanaged_secrets_filter`). Leave it `false` on first apply if
  `secretmanager.googleapis.com` is being enabled in the same plan.
* **Migrating existing secrets without recreation.** Resources are keyed by `secret_id`
  (`this["<secret_id>"]`), IAM bindings by `"<secret_id>:<role>"`, and IAM members by
  `"<secret_id>:<role>:<member>"`, so existing secrets can move into this module with
  `moved` blocks without losing versions:

  ```hcl
  moved {
    from = google_secret_manager_secret.stripe_api_key
    to   = module.secrets.google_secret_manager_secret.this["stripe-api-key"]
  }

  moved {
    from = google_secret_manager_secret_iam_binding.stripe_api_key_accessor
    to   = module.secrets.google_secret_manager_secret_iam_binding.this["stripe-api-key:roles/secretmanager.secretAccessor"]
  }
  ```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11 |
| <a name="requirement_google"></a> [google](#requirement\_google) | >= 7.0 |
| <a name="requirement_random"></a> [random](#requirement\_random) | >= 3.7.1 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_google"></a> [google](#provider\_google) | >= 7.0 |
| <a name="provider_random"></a> [random](#provider\_random) | >= 3.7.1 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google_secret_manager_secret.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret) | resource |
| [google_secret_manager_secret_iam_binding.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_iam_binding) | resource |
| [google_secret_manager_secret_iam_member.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_iam_member) | resource |
| [google_secret_manager_secret_version.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_version) | resource |
| [google_secret_manager_secret_version.wo](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_version) | resource |
| [random_password.generated](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |
| [google_secret_manager_secrets.all](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/secret_manager_secrets) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_authoritative_iam"></a> [authoritative\_iam](#input\_authoritative\_iam) | Whether IAM grants are authoritative per (secret, role). When true (the default),<br/>the module uses google\_secret\_manager\_secret\_iam\_binding so console-added drift on<br/>managed roles is removed. Set to false to use additive<br/>google\_secret\_manager\_secret\_iam\_member resources instead. | `bool` | `true` | no |
| <a name="input_default_accessors"></a> [default\_accessors](#input\_default\_accessors) | IAM members granted roles/secretmanager.secretAccessor on every secret in var.secrets (merged with each secret's accessors). | `list(string)` | `[]` | no |
| <a name="input_default_labels"></a> [default\_labels](#input\_default\_labels) | Labels applied to every secret in var.secrets (per-secret labels override matching keys). | `map(string)` | `{}` | no |
| <a name="input_list_unmanaged_secrets"></a> [list\_unmanaged\_secrets](#input\_list\_unmanaged\_secrets) | Query the project with data.google\_secret\_manager\_secrets to populate the<br/>unmanaged\_secrets output. Defaults to false so callers without<br/>secretmanager.secrets.list permission or bootstrapping a new project pay no<br/>extra API call. | `bool` | `false` | no |
| <a name="input_project"></a> [project](#input\_project) | Google Cloud project ID in which to manage Secret Manager secrets. | `string` | n/a | yes |
| <a name="input_secret_values"></a> [secret\_values](#input\_secret\_values) | Optional map of secret\_id to plaintext (or base64 when is\_base64 = true) payload<br/>managed with secret\_data. Values passed here are stored in Terraform state; prefer<br/>container-only secrets or secret\_values\_wo to keep payloads out of state. | `map(string)` | `{}` | no |
| <a name="input_secret_values_wo"></a> [secret\_values\_wo](#input\_secret\_values\_wo) | Optional write-only map of secret\_id to payload managed with secret\_data\_wo<br/>(ephemeral, never written to Terraform state). Each key must match a secret in<br/>var.secrets with wo\_version set; increment wo\_version to push a new version. | `map(string)` | `{}` | no |
| <a name="input_secrets"></a> [secrets](#input\_secrets) | Secrets to create, keyed by secret\_id. By default each entry creates an empty<br/>secret container (add versions out-of-band with `gcloud secrets versions add`).<br/>To have Terraform manage a version, choose one of:<br/>- generate\_password (set generate\_password.wo\_version for an ephemeral password<br/>  that never enters Terraform state, or omit it to expose the value in the<br/>  sensitive generated\_passwords output)<br/>- wo\_version paired with a matching key in secret\_values\_wo (write-only, out of state)<br/>- a matching key in secret\_values (standard secret\_data, stored in state) | <pre>map(object({<br/>    accessors           = optional(list(string), [])<br/>    annotations         = optional(map(string))<br/>    deletion_protection = optional(bool)<br/>    expire_time         = optional(string)<br/>    generate_password = optional(object({<br/>      length           = optional(number, 32)<br/>      lower            = optional(bool)<br/>      min_lower        = optional(number)<br/>      min_numeric      = optional(number)<br/>      min_special      = optional(number)<br/>      min_upper        = optional(number)<br/>      numeric          = optional(bool)<br/>      override_special = optional(string)<br/>      special          = optional(bool, false)<br/>      upper            = optional(bool)<br/>      wo_version       = optional(number)<br/>    }))<br/>    iam       = optional(map(list(string)), {})<br/>    is_base64 = optional(bool, false)<br/>    labels    = optional(map(string), {})<br/>    replication = optional(object({<br/>      kms_key_name = optional(string)<br/>      user_managed = optional(list(object({<br/>        location     = string<br/>        kms_key_name = optional(string)<br/>      })))<br/>    }))<br/>    rotation = optional(object({<br/>      next_rotation_time = string<br/>      rotation_period    = string<br/>    }))<br/>    topics                  = optional(list(string), [])<br/>    ttl                     = optional(string)<br/>    version_deletion_policy = optional(string)<br/>    version_destroy_ttl     = optional(string)<br/>    wo_version              = optional(number)<br/>  }))</pre> | `{}` | no |
| <a name="input_unmanaged_secrets_filter"></a> [unmanaged\_secrets\_filter](#input\_unmanaged\_secrets\_filter) | Optional Secret Manager list filter passed to data.google\_secret\_manager\_secrets when list\_unmanaged\_secrets is true. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_generated_passwords"></a> [generated\_passwords](#output\_generated\_passwords) | Non-ephemeral generated passwords keyed by secret\_id (sensitive). Secrets using generate\_password.wo\_version are ephemeral and omitted from this output and from state. |
| <a name="output_secret_versions"></a> [secret\_versions](#output\_secret\_versions) | Managed secret version metadata (id, name, version) keyed by secret\_id. |
| <a name="output_secrets"></a> [secrets](#output\_secrets) | The google\_secret\_manager\_secret resources, keyed by secret\_id. |
| <a name="output_unmanaged_secrets"></a> [unmanaged\_secrets](#output\_unmanaged\_secrets) | Secret IDs in the project that are not managed by this module (sorted list of strings, or null when list\_unmanaged\_secrets is false). |
<!-- END_TF_DOCS -->

## Using this module with an AI agent

Altissimo publishes an [agent skill](https://github.com/altissimo-hq/agent-skills) for its
Terraform modules. It teaches AI coding agents how this module behaves, what to check
before an apply, how to upgrade it, and how to report a problem.

- **Claude Code:** `/plugin marketplace add altissimo-hq/agent-skills`, then
  `/plugin install terraform-modules@altissimo-skills`
- **Codex:** `codex plugin marketplace add https://github.com/altissimo-hq/agent-skills.git`,
  then `codex plugin add terraform-modules@altissimo-skills`
- **Other agents:** see the [agent-skills README](https://github.com/altissimo-hq/agent-skills#readme).
