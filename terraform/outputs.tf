output "bucket_name" {
  description = "GCS bucket name — used in Cloud Run environment variables (GCS_BUCKET_NAME)"
  value       = google_storage_bucket.dashboard_data.name
}

output "bucket_runs_json_url" {
  description = "Public URL to fetch runs.json — paste into dashboard.html DATA_URL"
  value       = "https://storage.googleapis.com/${google_storage_bucket.dashboard_data.name}/runs.json"
}

output "vercel_dashboard_url" {
  description = "Vercel dashboard URL — set after `vercel --prod` deploy from dashboard/ directory"
  value       = "https://running-dashboard-v2.vercel.app"
}

output "cloud_run_service_account_email" {
  description = "Service account email — used in cloudrun.tf (Phase 5)"
  value       = google_service_account.cloud_run_sa.email
}
