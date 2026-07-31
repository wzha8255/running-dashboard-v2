# ── Artifact Registry ─────────────────────────────────────────────────────────
# Container images live here. Build and push before running `terraform apply`
# for the first time:
#
#   IMAGE_BASE="australia-southeast1-docker.pkg.dev/christine-dev/running-dashboard"
#
#   docker build -t $IMAGE_BASE/webhook-receiver:latest  services/webhook_receiver/
#   docker build -t $IMAGE_BASE/data-processor:latest    services/data_processor/
#   docker push $IMAGE_BASE/webhook-receiver:latest
#   docker push $IMAGE_BASE/data-processor:latest
#
# Subsequent deploys: push a new image, then `gcloud run deploy --image=...`
# or re-run `terraform apply`. Terraform ignores image changes after initial
# creation (lifecycle.ignore_changes = [template]) so gcloud and Terraform
# don't fight over the revision.

resource "google_artifact_registry_repository" "services" {
  repository_id = "running-dashboard"
  location      = var.region
  format        = "DOCKER"
  description   = "Container images for running dashboard Cloud Run services"
  depends_on    = [google_project_service.apis]
}

locals {
  image_base = "${var.region}-docker.pkg.dev/${var.project_id}/running-dashboard"
}

# Data source to get the numeric project ID (needed for Pub/Sub service agent email)
data "google_project" "project" {}

# ── Cloud Run: Webhook Receiver ────────────────────────────────────────────────

resource "google_cloud_run_v2_service" "webhook_receiver" {
  name     = "strava-webhook-receiver"
  location = var.region

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = 3
    }

    containers {
      image = "${local.image_base}/webhook-receiver:latest"

      resources {
        limits = {
          cpu    = "1"
          memory = "256Mi"
        }
      }

      # Plain env vars
      env { name = "GCP_PROJECT_ID";    value = var.project_id }
      env { name = "STRAVA_ATHLETE_ID"; value = var.strava_athlete_id }
      env { name = "PUBSUB_TOPIC_ID";   value = google_pubsub_topic.activity_events.name }

      # Secret env vars — Cloud Run fetches from Secret Manager at startup
      env {
        name = "WEBHOOK_VERIFY_TOKEN"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.webhook_verify_token.secret_id
            version = "latest"
          }
        }
      }
    }
  }

  # Terraform manages config; image updates are done via `gcloud run deploy --image`.
  # Without this, terraform apply after a gcloud deploy would revert the image.
  lifecycle {
    ignore_changes = [template]
  }

  depends_on = [
    google_project_service.apis,
    google_artifact_registry_repository.services,
    google_secret_manager_secret_version.webhook_verify_token,
  ]
}

# Strava calls the webhook receiver from outside GCP — must be publicly accessible.
# The WEBHOOK_VERIFY_TOKEN provides its own authentication layer.
resource "google_cloud_run_v2_service_iam_member" "webhook_receiver_public" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.webhook_receiver.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# ── Cloud Run: Data Processor ──────────────────────────────────────────────────

resource "google_cloud_run_v2_service" "data_processor" {
  name     = "strava-data-processor"
  location = var.region

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = 3
    }

    containers {
      image = "${local.image_base}/data-processor:latest"

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }

      env { name = "GCP_PROJECT_ID";  value = var.project_id }
      env { name = "GCS_BUCKET_NAME"; value = google_storage_bucket.dashboard_data.name }

      env {
        name = "STRAVA_CLIENT_ID"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.strava_client_id.secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "STRAVA_CLIENT_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.strava_client_secret.secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "STRAVA_REFRESH_TOKEN"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.strava_refresh_token.secret_id
            version = "latest"
          }
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [template]
  }

  depends_on = [
    google_project_service.apis,
    google_artifact_registry_repository.services,
    google_secret_manager_secret_version.strava_client_id,
    google_secret_manager_secret_version.strava_client_secret,
    google_secret_manager_secret_version.strava_refresh_token,
  ]
}

# Data processor is NOT public — only Pub/Sub and Cloud Scheduler can invoke it.

# Pub/Sub service agent (managed by Google) needs invoker access to push messages.
resource "google_cloud_run_v2_service_iam_member" "data_processor_pubsub" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.data_processor.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:service-${data.google_project.project.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

# Our Cloud Run SA is also used by Cloud Scheduler as the OIDC identity.
# It needs invoker access on the service it's calling.
resource "google_cloud_run_v2_service_iam_member" "data_processor_scheduler" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.data_processor.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}
