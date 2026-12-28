module "secrets" {
  source = "../.."

  project = "my-gcp-project"

  default_labels = {
    env = "dev"
  }

  default_accessors = [
    "serviceAccount:app@my-gcp-project.iam.gserviceaccount.com",
  ]

  secrets = {
    # Container-only secret (add versions out-of-band via `gcloud secrets versions add`)
    "third-party-api-key" = {
      labels = {
        service = "third-party"
        type    = "api-key"
      }
      accessors = [
        "serviceAccount:worker@my-gcp-project.iam.gserviceaccount.com",
      ]
    }

    # Ephemeral auto-generated password (never enters Terraform state; bump wo_version to rotate)
    "app-secret-key" = {
      labels = {
        type = "secret-key"
      }
      generate_password = {
        length           = 50
        special          = true
        override_special = "!@#$%^&*(-_=+)"
        wo_version       = 1
      }
    }

    # State-tracked generated password (available via module.secrets.generated_passwords["db-password"])
    "db-password" = {
      labels = {
        service = "postgres"
        type    = "password"
      }
      generate_password = {
        length  = 32
        special = false
      }
    }

    # External write-only payload with custom IAM role
    "webhook-signing-key" = {
      wo_version = 1
      iam = {
        "roles/secretmanager.viewer" = ["group:engineering@example.com"]
      }
    }
  }

  secret_values_wo = {
    "webhook-signing-key" = "replace-with-ephemeral-or-external-value"
  }

  list_unmanaged_secrets = true
}
