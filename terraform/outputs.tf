output "bucket_name" {
  description = "GCS bucket name — used in Cloud Run environment variables (GCS_BUCKET_NAME)"
  value       = google_storage_bucket.dashboard_data.name
}

output "bucket_runs_json_url" {
  description = "Public URL to fetch runs.json — paste into dashboard.html DATA_URL"
  value       = "https://storage.googleapis.com/${google_storage_bucket.dashboard_data.name}/runs.json"
}

output "firebase_hosting_url" {
  description = "Firebase Hosting URL — where the PWA is served"
  value       = "https://${google_firebase_hosting_site.dashboard.site_id}.web.app"
}

output "cloud_run_service_account_email" {
  description = "Service account email — used in cloudrun.tf (Phase 5)"
  value       = google_service_account.cloud_run_sa.email
}
