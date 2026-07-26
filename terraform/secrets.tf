# Secret Manager secrets for Strava credentials.
# Each secret has two resources:
#   1. google_secret_manager_secret  — creates the secret "container"
#   2. google_secret_manager_secret_version — stores the actual value
#
# The values come from terraform.tfvars (never committed to git).

resource "google_secret_manager_secret" "strava_client_id" {
  secret_id = "strava-client-id"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "strava_client_id" {
  secret      = google_secret_manager_secret.strava_client_id.id
  secret_data = var.strava_client_id
}

resource "google_secret_manager_secret" "strava_client_secret" {
  secret_id = "strava-client-secret"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "strava_client_secret" {
  secret      = google_secret_manager_secret.strava_client_secret.id
  secret_data = var.strava_client_secret
}

resource "google_secret_manager_secret" "strava_refresh_token" {
  secret_id = "strava-refresh-token"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "strava_refresh_token" {
  secret      = google_secret_manager_secret.strava_refresh_token.id
  secret_data = var.strava_refresh_token
}

# The webhook receiver generates and validates this token with Strava
# during the one-time webhook subscription setup.
resource "google_secret_manager_secret" "webhook_verify_token" {
  secret_id = "webhook-verify-token"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "webhook_verify_token" {
  secret      = google_secret_manager_secret.webhook_verify_token.id
  secret_data = var.webhook_verify_token
}
