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
  description = "Service account email — used by both Cloud Run services and Cloud Scheduler OIDC"
  value       = google_service_account.cloud_run_sa.email
}

output "webhook_receiver_url" {
  description = "Webhook receiver URL — register this with Strava as your webhook callback URL"
  value       = google_cloud_run_v2_service.webhook_receiver.uri
}

output "data_processor_url" {
  description = "Data processor URL — used by Pub/Sub push subscription and Cloud Scheduler"
  value       = google_cloud_run_v2_service.data_processor.uri
}

output "artifact_registry_image_base" {
  description = "Image base path — prefix for docker build/push commands"
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/running-dashboard"
}
