terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    # google-beta was used for Firebase resources — removed in favour of Firebase CLI setup.
    # Kept here as a comment in case Firebase Terraform resources are added back later.
    # google-beta = {
    #   source  = "hashicorp/google-beta"
    #   version = "~> 5.0"
    # }
  }
}
