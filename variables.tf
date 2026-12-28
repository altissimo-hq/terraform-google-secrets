variable "authoritative_iam" {
  description = <<-EOT
    Whether IAM grants are authoritative per (secret, role). When true (the default),
    the module uses google_secret_manager_secret_iam_binding so console-added drift on
    managed roles is removed. Set to false to use additive
    google_secret_manager_secret_iam_member resources instead.
  EOT
  type        = bool
  default     = true
}

variable "default_accessors" {
  description = "IAM members granted roles/secretmanager.secretAccessor on every secret in var.secrets (merged with each secret's accessors)."
  type        = list(string)
  default     = []
}

variable "default_labels" {
  description = "Labels applied to every secret in var.secrets (per-secret labels override matching keys)."
  type        = map(string)
  default     = {}
}

variable "list_unmanaged_secrets" {
  description = <<-EOT
    Query the project with data.google_secret_manager_secrets to populate the
    unmanaged_secrets output. Defaults to false so callers without
    secretmanager.secrets.list permission or bootstrapping a new project pay no
    extra API call.
  EOT
  type        = bool
  default     = false
}

variable "project" {
  description = "Google Cloud project ID in which to manage Secret Manager secrets."
  type        = string
}

variable "secret_values" {
  description = <<-EOT
    Optional map of secret_id to plaintext (or base64 when is_base64 = true) payload
    managed with secret_data. Values passed here are stored in Terraform state; prefer
    container-only secrets or secret_values_wo to keep payloads out of state.
  EOT
  type        = map(string)
  sensitive   = true
  default     = {}

  validation {
    condition = alltrue([
      for k in nonsensitive(keys(var.secret_values)) :
      contains(keys(var.secrets), k)
    ])
    error_message = "Every key in secret_values must match a secret defined in var.secrets."
  }

  validation {
    condition = alltrue([
      for k in nonsensitive(keys(var.secret_values)) :
      !contains(keys(var.secrets), k) ? true : (
        var.secrets[k].generate_password == null && var.secrets[k].wo_version == null
      )
    ])
    error_message = "A secret in secret_values cannot also set generate_password or wo_version."
  }
}

variable "secret_values_wo" {
  description = <<-EOT
    Optional write-only map of secret_id to payload managed with secret_data_wo
    (ephemeral, never written to Terraform state). Each key must match a secret in
    var.secrets with wo_version set; increment wo_version to push a new version.
  EOT
  type        = map(string)
  ephemeral   = true
  sensitive   = true
  default     = {}

  validation {
    condition = alltrue([
      for k in keys(var.secret_values_wo) :
      contains(keys(var.secrets), k) && (
        contains(keys(var.secrets), k) ? (
          var.secrets[k].wo_version != null && var.secrets[k].generate_password == null
        ) : false
      )
    ])
    error_message = "Every key in secret_values_wo must match a secret in var.secrets with wo_version set and generate_password unset."
  }
}

variable "secrets" {
  description = <<-EOT
    Secrets to create, keyed by secret_id. By default each entry creates an empty
    secret container (add versions out-of-band with `gcloud secrets versions add`).
    To have Terraform manage a version, choose one of:
    - generate_password (set generate_password.wo_version for an ephemeral password
      that never enters Terraform state, or omit it to expose the value in the
      sensitive generated_passwords output)
    - wo_version paired with a matching key in secret_values_wo (write-only, out of state)
    - a matching key in secret_values (standard secret_data, stored in state)
  EOT
  type = map(object({
    accessors           = optional(list(string), [])
    annotations         = optional(map(string))
    deletion_protection = optional(bool)
    expire_time         = optional(string)
    generate_password = optional(object({
      length           = optional(number, 32)
      lower            = optional(bool)
      min_lower        = optional(number)
      min_numeric      = optional(number)
      min_special      = optional(number)
      min_upper        = optional(number)
      numeric          = optional(bool)
      override_special = optional(string)
      special          = optional(bool, false)
      upper            = optional(bool)
      wo_version       = optional(number)
    }))
    iam       = optional(map(list(string)), {})
    is_base64 = optional(bool, false)
    labels    = optional(map(string), {})
    replication = optional(object({
      kms_key_name = optional(string)
      user_managed = optional(list(object({
        location     = string
        kms_key_name = optional(string)
      })))
    }))
    rotation = optional(object({
      next_rotation_time = string
      rotation_period    = string
    }))
    topics                  = optional(list(string), [])
    ttl                     = optional(string)
    version_deletion_policy = optional(string)
    version_destroy_ttl     = optional(string)
    wo_version              = optional(number)
  }))
  default = {}

  validation {
    condition = alltrue([
      for k, v in var.secrets :
      !(v.generate_password != null && v.wo_version != null)
    ])
    error_message = "Set wo_version inside generate_password (for ephemeral generated passwords) or at the secret level (for secret_values_wo), not both."
  }

  validation {
    condition = alltrue([
      for k, v in var.secrets :
      v.version_deletion_policy == null ? true : contains(["DELETE", "DISABLE", "ABANDON"], v.version_deletion_policy)
    ])
    error_message = "version_deletion_policy must be one of DELETE, DISABLE, or ABANDON."
  }

  validation {
    condition = alltrue([
      for k, v in var.secrets :
      v.wo_version == null ? true : v.wo_version >= 1
    ])
    error_message = "wo_version must be a positive integer (>= 1)."
  }

  validation {
    condition = alltrue([
      for k, v in var.secrets :
      v.generate_password == null ? true : (
        v.generate_password.wo_version == null ? true : v.generate_password.wo_version >= 1
      )
    ])
    error_message = "generate_password.wo_version must be a positive integer (>= 1)."
  }

  validation {
    condition = alltrue([
      for k, v in var.secrets :
      !(v.ttl != null && v.expire_time != null)
    ])
    error_message = "ttl and expire_time are mutually exclusive."
  }

  validation {
    condition = alltrue([
      for k, v in var.secrets :
      v.replication == null ? true : (
        v.replication.user_managed == null ? true : length(v.replication.user_managed) > 0
      )
    ])
    error_message = "replication.user_managed must contain at least one replica when specified."
  }
}

variable "unmanaged_secrets_filter" {
  description = "Optional Secret Manager list filter passed to data.google_secret_manager_secrets when list_unmanaged_secrets is true."
  type        = string
  default     = null
}
