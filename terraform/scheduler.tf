# Cloud Scheduler replaces the Mac mini cron for batch Strava syncs.
# Both jobs call the data processor's /batch endpoint with OIDC authentication.
#
# OIDC flow:
#   Cloud Scheduler generates an OIDC token for our Cloud Run SA →
#   sends it in the Authorization header →
#   Cloud Run verifies the token and allows the request (invoker IAM granted in cloudrun.tf)
#
# For Cloud Scheduler to generate OIDC tokens for our SA, the Cloud Scheduler
# service agent must have token creator permission on that SA.

resource "google_service_account_iam_member" "scheduler_token_creator" {
  service_account_id = google_service_account.cloud_run_sa.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:service-${data.google_project.project.number}@gcp-sa-cloudscheduler.iam.gserviceaccount.com"
}

# ── Incremental sync — weekdays 8am ───────────────────────────────────────────
# Fetches activities from the last 14 days.
# Catches any webhook events that failed or were missed overnight.

resource "google_cloud_scheduler_job" "incremental_sync" {
  name             = "strava-incremental-sync"
  description      = "Fetch last 14 days of Strava activities — weekdays 8am AEDT"
  schedule         = "0 8 * * 1-5"
  time_zone        = "Australia/Sydney"
  region           = var.region
  attempt_deadline = "320s"

  http_target {
    uri         = "${google_cloud_run_v2_service.data_processor.uri}/batch?mode=incremental"
    http_method = "POST"

    oidc_token {
      service_account_email = google_service_account.cloud_run_sa.email
      audience              = google_cloud_run_v2_service.data_processor.uri
    }
  }

  depends_on = [
    google_project_service.apis,
    google_cloud_run_v2_service.data_processor,
    google_service_account_iam_member.scheduler_token_creator,
  ]
}

# ── Full sync — Sunday 11pm ────────────────────────────────────────────────────
# Fetches all activities from the last 12 months.
# Full data integrity reset: corrects any edits or gaps in runs.json.

resource "google_cloud_scheduler_job" "full_sync" {
  name             = "strava-full-sync"
  description      = "Full refresh of last 12 months of Strava activities — Sunday 11pm AEDT"
  schedule         = "0 23 * * 0"
  time_zone        = "Australia/Sydney"
  region           = var.region
  attempt_deadline = "320s"

  http_target {
    uri         = "${google_cloud_run_v2_service.data_processor.uri}/batch?mode=full"
    http_method = "POST"

    oidc_token {
      service_account_email = google_service_account.cloud_run_sa.email
      audience              = google_cloud_run_v2_service.data_processor.uri
    }
  }

  depends_on = [
    google_project_service.apis,
    google_cloud_run_v2_service.data_processor,
    google_service_account_iam_member.scheduler_token_creator,
  ]
}
