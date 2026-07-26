# Firebase Hosting was considered but removed from this project.
#
# The google_firebase_project API returns PERMISSION_DENIED even for project
# Owners when organisation policies restrict Firebase linking — a known GCP
# org-policy limitation that can't be worked around without org-admin access.
#
# Dashboard hosting decision: Vercel (see ARCHITECTURE.md "Dashboard Hosting"
# section). Vercel provides the same CDN, HTTPS, and PWA support with zero
# additional GCP setup. The dashboard.html is deployed to Vercel via
# `vercel --prod` from the dashboard/ directory.
#
# If Firebase Hosting is ever needed in a different GCP project/org:
#   firebase projects:addfirebase <project-id>
#   firebase init hosting
#   firebase deploy --only hosting
