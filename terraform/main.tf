provider "google" {
  project = var.project_id
  region  = var.region
}

# Enable all required GCP APIs up-front.
# disable_on_destroy = false: don't disable APIs when you run `terraform destroy` —
# other resources in the project may depend on them.
# Note: Firebase APIs removed — dashboard is hosted on Vercel, not Firebase Hosting.
resource "google_project_service" "apis" {
  for_each = toset([
    "run.googleapis.com",              # Cloud Run (Phase 2 + 3)
    "pubsub.googleapis.com",           # Pub/Sub (Phase 2 + 3)
    "cloudscheduler.googleapis.com",   # Cloud Scheduler (Phase 4)
    "storage.googleapis.com",          # Cloud Storage — runs.json bucket
    "secretmanager.googleapis.com",    # Secret Manager — Strava credentials
    "iam.googleapis.com",              # IAM — service account management
    "artifactregistry.googleapis.com", # Artifact Registry — container images (Phase 5)
  ])

  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}
