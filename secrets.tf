resource "google_secret_manager_secret" "this" {
  for_each = var.secrets

  project             = var.project
  secret_id           = each.key
  labels              = merge(var.default_labels, each.value.labels == null ? {} : each.value.labels)
  annotations         = each.value.annotations
  deletion_protection = each.value.deletion_protection
  expire_time         = each.value.expire_time
  ttl                 = each.value.ttl
  version_destroy_ttl = each.value.version_destroy_ttl

  replication {
    dynamic "auto" {
      for_each = each.value.replication == null || each.value.replication.user_managed == null ? [1] : []
      content {
        dynamic "customer_managed_encryption" {
          for_each = each.value.replication != null && each.value.replication.kms_key_name != null ? [each.value.replication.kms_key_name] : []
          content {
            kms_key_name = customer_managed_encryption.value
          }
        }
      }
    }

    dynamic "user_managed" {
      for_each = each.value.replication != null && each.value.replication.user_managed != null ? [each.value.replication.user_managed] : []
      content {
        dynamic "replicas" {
          for_each = user_managed.value
          content {
            location = replicas.value.location
            dynamic "customer_managed_encryption" {
              for_each = replicas.value.kms_key_name != null ? [replicas.value.kms_key_name] : []
              content {
                kms_key_name = customer_managed_encryption.value
              }
            }
          }
        }
      }
    }
  }

  dynamic "topics" {
    for_each = each.value.topics == null ? [] : each.value.topics
    content {
      name = topics.value
    }
  }

  dynamic "rotation" {
    for_each = each.value.rotation != null ? [each.value.rotation] : []
    content {
      next_rotation_time = rotation.value.next_rotation_time
      rotation_period    = rotation.value.rotation_period
    }
  }
}

resource "random_password" "generated" {
  for_each = local.generated_passwords

  length           = each.value.length == null ? 32 : each.value.length
  lower            = each.value.lower
  min_lower        = each.value.min_lower
  min_numeric      = each.value.min_numeric
  min_special      = each.value.min_special
  min_upper        = each.value.min_upper
  numeric          = each.value.numeric
  override_special = each.value.override_special
  special          = each.value.special == null ? false : each.value.special
  upper            = each.value.upper
}

ephemeral "random_password" "generated_wo" {
  for_each = local.generated_passwords_wo

  length           = each.value.length == null ? 32 : each.value.length
  lower            = each.value.lower
  min_lower        = each.value.min_lower
  min_numeric      = each.value.min_numeric
  min_special      = each.value.min_special
  min_upper        = each.value.min_upper
  numeric          = each.value.numeric
  override_special = each.value.override_special
  special          = each.value.special == null ? false : each.value.special
  upper            = each.value.upper
}

resource "google_secret_manager_secret_version" "this" {
  for_each = local.standard_version_secrets

  secret = google_secret_manager_secret.this[each.key].id
  secret_data = contains(keys(local.generated_passwords), each.key) ? (
    random_password.generated[each.key].result
  ) : var.secret_values[each.key]
  is_secret_data_base64 = each.value.is_base64 == null ? false : each.value.is_base64
  deletion_policy       = each.value.version_deletion_policy

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_secret_manager_secret_version" "wo" {
  for_each = local.wo_version_secrets

  secret = google_secret_manager_secret.this[each.key].id
  secret_data_wo = contains(keys(local.generated_passwords_wo), each.key) ? (
    ephemeral.random_password.generated_wo[each.key].result
  ) : var.secret_values_wo[each.key]
  secret_data_wo_version = contains(keys(local.generated_passwords_wo), each.key) ? (
    each.value.generate_password.wo_version
  ) : each.value.wo_version
  is_secret_data_base64 = each.value.is_base64 == null ? false : each.value.is_base64
  deletion_policy       = each.value.version_deletion_policy

  lifecycle {
    create_before_destroy = true
  }
}

data "google_secret_manager_secrets" "all" {
  count   = var.list_unmanaged_secrets ? 1 : 0
  project = var.project
  filter  = var.unmanaged_secrets_filter
}
