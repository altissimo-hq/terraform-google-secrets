mock_provider "google" {}
mock_provider "random" {}

run "minimal_empty_secrets" {
  command = plan

  variables {
    project = "example-project"
  }

  assert {
    condition     = length(google_secret_manager_secret.this) == 0
    error_message = "Expected zero secrets when var.secrets is empty."
  }

  assert {
    condition     = output.unmanaged_secrets == null
    error_message = "Expected unmanaged_secrets to be null when list_unmanaged_secrets is false."
  }
}

run "container_only_with_defaults_and_explicit_nulls" {
  command = plan

  variables {
    project = "example-project"
    default_labels = {
      env = "prod"
    }
    default_accessors = [
      "serviceAccount:default@example-project.iam.gserviceaccount.com",
    ]
    secrets = {
      "api-key" = {
        labels = {
          service = "payments"
        }
        accessors = [
          "serviceAccount:api@example-project.iam.gserviceaccount.com",
          "serviceAccount:default@example-project.iam.gserviceaccount.com",
        ]
      }
      "explicit-nulls" = {
        accessors = null
        iam       = null
        labels    = null
        topics    = null
        is_base64 = null
      }
    }
  }

  assert {
    condition     = length(google_secret_manager_secret.this) == 2
    error_message = "Expected 2 secret containers."
  }

  assert {
    condition     = google_secret_manager_secret.this["api-key"].labels["env"] == "prod" && google_secret_manager_secret.this["api-key"].labels["service"] == "payments"
    error_message = "Expected default_labels and per-secret labels to merge."
  }

  assert {
    condition     = length(google_secret_manager_secret_iam_binding.this["api-key:roles/secretmanager.secretAccessor"].members) == 2
    error_message = "Expected accessors to merge and deduplicate with default_accessors."
  }

  assert {
    condition     = length(google_secret_manager_secret_iam_member.this) == 0
    error_message = "Expected zero iam_member resources in authoritative_iam = true mode."
  }

  assert {
    condition     = length(google_secret_manager_secret_version.this) == 0 && length(google_secret_manager_secret_version.wo) == 0
    error_message = "Expected zero secret versions for container-only secrets."
  }
}

run "non_authoritative_iam_and_custom_roles" {
  command = plan

  variables {
    project           = "example-project"
    authoritative_iam = false
    secrets = {
      "shared-secret" = {
        accessors = [
          "serviceAccount:a@example-project.iam.gserviceaccount.com",
        ]
        iam = {
          "roles/secretmanager.secretAccessor" = ["serviceAccount:b@example-project.iam.gserviceaccount.com"]
          "roles/secretmanager.viewer"         = ["group:devs@example.com"]
          "roles/secretmanager.admin"          = []
        }
      }
    }
  }

  assert {
    condition     = length(google_secret_manager_secret_iam_binding.this) == 0
    error_message = "Expected zero iam_binding resources when authoritative_iam = false."
  }

  assert {
    condition     = length(google_secret_manager_secret_iam_member.this) == 3
    error_message = "Expected 3 iam_member resources (2 accessors + 1 viewer, with empty admin role filtered out)."
  }
}

run "generated_passwords_and_versions" {
  command = plan

  variables {
    project = "example-project"
    secrets = {
      "db-password" = {
        generate_password = {
          length  = 24
          special = false
        }
      }
      "django-secret-key" = {
        generate_password = {
          length           = 50
          special          = true
          override_special = "!@#$%^&*(-_=+)"
          wo_version       = 1
        }
      }
      "database-url" = {
        version_deletion_policy = "DISABLE"
      }
      "sa-key" = {
        is_base64  = true
        wo_version = 1
      }
    }
    secret_values = {
      "database-url" = "postgresql://user:pass@10.0.0.1:5432/app"
    }
    secret_values_wo = {
      "sa-key" = "ZmFrZS1iYXNlNjQtcGF5bG9hZA=="
    }
  }

  assert {
    condition     = length(random_password.generated) == 1
    error_message = "Expected 1 non-ephemeral random_password resource (db-password)."
  }

  assert {
    condition     = length(google_secret_manager_secret_version.this) == 2
    error_message = "Expected 2 standard secret_data versions (db-password, database-url)."
  }

  assert {
    condition     = length(google_secret_manager_secret_version.wo) == 2
    error_message = "Expected 2 write-only secret_data_wo versions (django-secret-key, sa-key)."
  }

  assert {
    condition     = google_secret_manager_secret_version.wo["sa-key"].is_secret_data_base64 == true
    error_message = "Expected is_secret_data_base64 = true on sa-key."
  }

  assert {
    condition     = google_secret_manager_secret_version.this["database-url"].deletion_policy == "DISABLE"
    error_message = "Expected version_deletion_policy = DISABLE on database-url."
  }
}

run "user_managed_replication_and_rotation" {
  command = plan

  variables {
    project = "example-project"
    secrets = {
      "regional-secret" = {
        deletion_protection = true
        version_destroy_ttl = "86400s"
        replication = {
          user_managed = [
            {
              location     = "us-east1"
              kms_key_name = "projects/example-project/locations/us-east1/keyRings/kr/cryptoKeys/k"
            },
            {
              location = "us-central1"
            },
          ]
        }
        topics = ["projects/example-project/topics/secret-rotation"]
        rotation = {
          next_rotation_time = "2027-01-01T00:00:00Z"
          rotation_period    = "2592000s"
        }
      }
    }
  }

  assert {
    condition     = length(google_secret_manager_secret.this["regional-secret"].replication[0].user_managed) == 1
    error_message = "Expected user_managed replication block."
  }

  assert {
    condition     = length(google_secret_manager_secret.this["regional-secret"].replication[0].auto) == 0
    error_message = "Expected no auto replication block when user_managed is configured."
  }
}

run "unmanaged_secrets_detection" {
  command = plan

  variables {
    project                = "example-project"
    list_unmanaged_secrets = true
    secrets = {
      "managed-a" = {}
    }
  }

  override_data {
    target = data.google_secret_manager_secrets.all[0]
    values = {
      secrets = [
        { secret_id = "managed-a" },
        { secret_id = "stray-z" },
        { secret_id = "stray-b" },
      ]
    }
  }

  assert {
    condition     = output.unmanaged_secrets == tolist(["stray-b", "stray-z"])
    error_message = "Expected sorted list of unmanaged secret IDs."
  }
}

run "reject_orphan_secret_value_wo" {
  command = plan

  variables {
    project = "example-project"
    secrets = {
      "no-wo-version" = {}
    }
    secret_values_wo = {
      "no-wo-version" = "secret"
    }
  }

  expect_failures = [
    var.secret_values_wo,
  ]
}

run "reject_orphan_secret_value" {
  command = plan

  variables {
    project = "example-project"
    secrets = {}
    secret_values = {
      "does-not-exist" = "value"
    }
  }

  expect_failures = [
    var.secret_values,
  ]
}

run "reject_conflicting_version_sources" {
  command = plan

  variables {
    project = "example-project"
    secrets = {
      "conflict" = {
        wo_version = 1
        generate_password = {
          length = 16
        }
      }
    }
  }

  expect_failures = [
    var.secrets,
  ]
}

run "reject_invalid_deletion_policy" {
  command = plan

  variables {
    project = "example-project"
    secrets = {
      "bad-policy" = {
        version_deletion_policy = "INVALID"
      }
    }
  }

  expect_failures = [
    var.secrets,
  ]
}

run "reject_ttl_and_expire_time_together" {
  command = plan

  variables {
    project = "example-project"
    secrets = {
      "bad-expiry" = {
        ttl         = "3600s"
        expire_time = "2027-01-01T00:00:00Z"
      }
    }
  }

  expect_failures = [
    var.secrets,
  ]
}
