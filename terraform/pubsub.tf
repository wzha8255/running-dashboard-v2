# ── Pub/Sub Topic ─────────────────────────────────────────────────────────────
# strava-activity-events decouples the webhook receiver from the data processor.
# The receiver publishes here immediately; the processor subscribes and does the
# actual Strava API fetch + GCS write asynchronously.

resource "google_pubsub_topic" "activity_events" {
  name = "strava-activity-events"

  # Retain undelivered messages for 24 hours.
  # If the data processor is down briefly, messages queue here and deliver on recovery.
  message_retention_duration = "86400s"

  depends_on = [google_project_service.apis]
}

# ── Push Subscription ──────────────────────────────────────────────────────────
# Pub/Sub pushes messages directly to the data processor's /process endpoint.
# Using a push subscription (rather than pull) means the processor doesn't need
# to poll — Pub/Sub delivers as soon as a message arrives.

resource "google_pubsub_subscription" "activity_processor" {
  name  = "strava-activity-processor"
  topic = google_pubsub_topic.activity_events.name

  push_config {
    push_endpoint = "${google_cloud_run_v2_service.data_processor.uri}/process"

    # OIDC token: Pub/Sub sends this in the Authorization header so Cloud Run
    # can verify the request is genuinely from Pub/Sub (not a random POST).
    oidc_token {
      service_account_email = google_service_account.cloud_run_sa.email
    }
  }

  # Exponential backoff: if the processor returns non-200, Pub/Sub waits before
  # retrying. Doubles each attempt: 10s → 20s → 40s → ... up to 600s (10 min).
  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }

  # How long the processor has to return 200 before Pub/Sub considers it a NACK.
  ack_deadline_seconds = 60

  # How long Pub/Sub holds unacknowledged messages before dropping them.
  message_retention_duration = "86400s"

  depends_on = [google_cloud_run_v2_service.data_processor]
}
