#!/bin/bash
# Purpose: To deploy the App to Cloud Run.

# Google Cloud Project ID
PROJECT_ID=YOUR_GCP_PROJECT_ID

# Google Cloud Region
LOCATION=us-central1

# Deploy app from source code (private; requires IAM authentication or IAP)
gcloud run deploy cloud-run-service --source . --region="$LOCATION" --project="$PROJECT_ID" --no-allow-unauthenticated
