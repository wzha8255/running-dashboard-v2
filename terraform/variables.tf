variable "project_id" {
  description = "GCP project ID"
  type        = string
  default     = "christine-dev"
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "australia-southeast1"
}

variable "strava_client_id" {
  description = "Strava API client ID — from https://www.strava.com/settings/api"
  type        = string
  sensitive   = true
}

variable "strava_client_secret" {
  description = "Strava API client secret — from https://www.strava.com/settings/api"
  type        = string
  sensitive   = true
}

variable "strava_refresh_token" {
  description = "Strava OAuth refresh token — obtained via OAuth flow"
  type        = string
  sensitive   = true
}

variable "webhook_verify_token" {
  description = "Secret string used to verify Strava webhook subscription challenge (you choose this value)"
  type        = string
  sensitive   = true
}

variable "strava_athlete_id" {
  description = "Your Strava athlete ID — used to filter webhook events to only your activities"
  type        = string
}
