# GCS bucket — single source of truth for runs.json
resource "google_storage_bucket" "dashboard_data" {
  name     = "${var.project_id}-running-dashboard"
  location = var.region

  # Uniform bucket-level access: use IAM only, not legacy per-object ACLs.
  # Required for the public read IAM binding below to work correctly.
  uniform_bucket_level_access = true

  versioning {
    enabled = true
  }

  # Keep only the 5 most recent versions of each object.
  # runs.json is overwritten on every refresh — old versions are just noise.
  lifecycle_rule {
    condition {
      num_newer_versions = 5
    }
    action {
      type = "Delete"
    }
  }

  # CORS: allow the Firebase-hosted dashboard to fetch runs.json directly
  # from the browser without a server-side proxy.
  cors {
    origin          = ["*"]
    method          = ["GET", "HEAD"]
    response_header = ["Content-Type", "Cache-Control"]
    max_age_seconds = 3600
  }

  depends_on = [google_project_service.apis]
}

# Make all objects in the bucket publicly readable.
# runs.json is not sensitive — it's just aggregated workout stats.
# The dashboard.html fetches it directly from the browser via fetch().
resource "google_storage_bucket_iam_member" "public_read" {
  bucket = google_storage_bucket.dashboard_data.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}
