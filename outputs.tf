output "generated_passwords" {
  description = "Non-ephemeral generated passwords keyed by secret_id (sensitive). Secrets using generate_password.wo_version are ephemeral and omitted from this output and from state."
  value       = { for k, p in random_password.generated : k => p.result }
  sensitive   = true
}

output "secret_versions" {
  description = "Managed secret version metadata (id, name, version) keyed by secret_id."
  value = merge(
    {
      for k, v in google_secret_manager_secret_version.this : k => {
        id      = v.id
        name    = v.name
        version = v.version
      }
    },
    {
      for k, v in google_secret_manager_secret_version.wo : k => {
        id      = v.id
        name    = v.name
        version = v.version
      }
    },
  )
}

output "secrets" {
  description = "The google_secret_manager_secret resources, keyed by secret_id."
  value       = google_secret_manager_secret.this
}

output "unmanaged_secrets" {
  description = "Secret IDs in the project that are not managed by this module (sorted list of strings, or null when list_unmanaged_secrets is false)."
  value = var.list_unmanaged_secrets ? sort(setsubtract(
    [for s in data.google_secret_manager_secrets.all[0].secrets : s.secret_id],
    keys(var.secrets),
  )) : null
}
