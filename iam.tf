resource "google_secret_manager_secret_iam_binding" "this" {
  for_each = var.authoritative_iam ? local.iam_bindings : {}

  project   = google_secret_manager_secret.this[each.value.secret_id].project
  secret_id = google_secret_manager_secret.this[each.value.secret_id].secret_id
  role      = each.value.role
  members   = each.value.members
}

resource "google_secret_manager_secret_iam_member" "this" {
  for_each = var.authoritative_iam ? {} : local.iam_members

  project   = google_secret_manager_secret.this[each.value.secret_id].project
  secret_id = google_secret_manager_secret.this[each.value.secret_id].secret_id
  role      = each.value.role
  member    = each.value.member
}
