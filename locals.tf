locals {
  # Generated passwords split by state-tracked vs ephemeral write-only
  generated_passwords = {
    for k, v in var.secrets : k => v.generate_password
    if v.generate_password != null && v.generate_password.wo_version == null
  }

  generated_passwords_wo = {
    for k, v in var.secrets : k => v.generate_password
    if v.generate_password != null && v.generate_password.wo_version != null
  }

  # Standard secret_data versions: explicit secret_values + non-ephemeral generated passwords
  secret_value_keys = nonsensitive(keys(var.secret_values))

  standard_version_secrets = {
    for k, v in var.secrets : k => v
    if contains(local.secret_value_keys, k) || contains(keys(local.generated_passwords), k)
  }

  # Write-only secret_data_wo versions: external secret_values_wo (wo_version) + ephemeral generated passwords
  wo_version_secrets = {
    for k, v in var.secrets : k => v
    if v.wo_version != null || contains(keys(local.generated_passwords_wo), k)
  }

  # Per-secret merged IAM map: role => distinct non-empty list(member)
  secret_iam_roles = {
    for secret_id, cfg in var.secrets : secret_id => {
      for role, members in merge(
        cfg.iam == null ? {} : cfg.iam,
        {
          "roles/secretmanager.secretAccessor" = distinct(concat(
            var.default_accessors,
            cfg.accessors == null ? [] : cfg.accessors,
            lookup(cfg.iam == null ? {} : cfg.iam, "roles/secretmanager.secretAccessor", []),
          ))
        },
      ) : role => distinct(members)
      if length(distinct(members)) > 0
    }
  }

  # Flattened (secret_id, role) bindings for authoritative_iam = true
  iam_bindings = merge([
    for secret_id, roles in local.secret_iam_roles : {
      for role, members in roles : "${secret_id}:${role}" => {
        secret_id = secret_id
        role      = role
        members   = members
      }
    }
  ]...)

  # Flattened (secret_id, role, member) entries for authoritative_iam = false
  iam_members = merge([
    for secret_id, roles in local.secret_iam_roles : merge([
      for role, members in roles : {
        for member in members : "${secret_id}:${role}:${member}" => {
          secret_id = secret_id
          role      = role
          member    = member
        }
      }
    ]...)
  ]...)
}
