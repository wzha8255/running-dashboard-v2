# Firebase uses the google-beta provider — Firebase Hosting resources
# are not yet in the stable google provider.

# Link the Firebase project to the existing GCP project.
# This is a one-time linkage; a GCP project can only be linked to Firebase once.
resource "google_firebase_project" "default" {
  provider   = google-beta
  project    = var.project_id
  depends_on = [google_project_service.apis]
}

# Create the Firebase Hosting site.
# The site_id becomes the subdomain: <site_id>.web.app and <site_id>.firebaseapp.com
resource "google_firebase_hosting_site" "dashboard" {
  provider   = google-beta
  project    = var.project_id
  site_id    = "${var.project_id}-dashboard"
  depends_on = [google_firebase_project.default]
}
