# Dedicated service account for both Cloud Run services.
# Using a single SA for both services keeps IAM simple at this scale;
# split into two SAs if you want stricter least-privilege in future.
resource "google_service_account" "cloud_run_sa" {
  account_id   = "running-dashboard-cr"
  display_name = "Running Dashboard — Cloud Run SA"
  description  = "Used by strava-webhook-receiver and strava-data-processor Cloud Run services"
}

# Access Strava credentials stored in Secret Manager
resource "google_project_iam_member" "secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# Read and write runs.json in the GCS bucket
resource "google_storage_bucket_iam_member" "bucket_object_admin" {
  bucket = google_storage_bucket.dashboard_data.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# Publish messages to Pub/Sub — needed by the webhook receiver
resource "google_project_iam_member" "pubsub_publisher" {
  project = var.project_id
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}
