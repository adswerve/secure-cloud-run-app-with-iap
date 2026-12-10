#!/bin/bash

# limitation: we are not deleting OAuth consent screen app. Change it back to INTERNAL manually (optional)

# Set environment variables
export PROJECT_ID=YOUR_GCP_PROJECT_ID
export GCLOUD_CONFIGURATION=YOUR_GCP_PROJECT_ID

gcloud config configurations activate $GCLOUD_CONFIGURATION
gcloud auth application-default set-quota-project $PROJECT_ID

export PROJECT_NUMBER=$(gcloud projects describe $PROJECT_ID --format='value(projectNumber)')
export REGION=us-central1
export CLOUD_RUN_SERVICE=cloud-run-service

# Log the values of the environment variables
echo "PROJECT_ID: $PROJECT_ID"
echo "GCLOUD_CONFIGURATION: $GCLOUD_CONFIGURATION"
echo "PROJECT_NUMBER: $PROJECT_NUMBER"
echo "REGION: $REGION"
echo "CLOUD_RUN_SERVICE: $CLOUD_RUN_SERVICE"

gcloud config configurations list

# Function to delete OAuth clients
delete_oauth_clients() {
    # Get the list of OAuth clients
    clients=$(gcloud alpha iap oauth-clients list projects/$PROJECT_NUMBER/brands/$PROJECT_NUMBER --format='value(name)')

    # Check if there are any clients
    if [ -z "$clients" ]; then
        echo "No OAuth clients found."
    else
        # Iterate through the clients and delete them
        while IFS= read -r client; do
            echo "Deleting OAuth client: $client"
            gcloud alpha iap oauth-clients delete "$client" --quiet
        done <<< "$clients"
    fi
}

# Delete OAuth clients
echo "Deleting OAuth clients..."
delete_oauth_clients

# Delete IAP OAuth brand
# gcloud alpha iap oauth-brands delete projects/$PROJECT_ID/brands/$PROJECT_NUMBER
# ERROR: (gcloud.alpha.iap.oauth-brands) Invalid choice: 'delete'.
# Maybe you meant:
#   gcloud projects delete
#   gcloud iap oauth-brands create
#   gcloud iap oauth-brands describe
#   gcloud iap oauth-brands list
#   gcloud projects remove-iam-policy-binding
#   gcloud alpha projects search
#   gcloud iap oauth-clients delete
#   gcloud iap web remove-iam-policy-binding


# Delete forwarding rule
gcloud compute forwarding-rules delete demo-iap-forwarding-rule --global --quiet

# Delete target HTTPS proxy
gcloud compute target-https-proxies delete demo-iap-http-proxy --quiet

# Delete SSL policy
gcloud compute ssl-policies delete demo-iap-ssl-policy --quiet

# Delete SSL certificate
gcloud compute ssl-certificates delete demo-iap-cert --global --quiet

# Delete static IP address
gcloud compute addresses delete demo-iap-ip --global --quiet

# Delete URL map
gcloud compute url-maps delete demo-iap-url-map --quiet

# Delete backend service
gcloud compute backend-services delete demo-iap-backend --global --quiet

# Delete network endpoint group
gcloud compute network-endpoint-groups delete demo-iap-neg --region=$REGION --quiet

# Delete Cloud Run service
# gcloud run services delete $CLOUD_RUN_SERVICE --region=$REGION --quiet

# Revoke IAP service agent's Cloud Run Invoker binding and ensure public access remains disabled.
# Keep --ingress internal-and-cloud-load-balancing (do NOT switch to --ingress all)
# so removing IAP does not expose the Cloud Run service publicly.
gcloud run services remove-iam-policy-binding "$CLOUD_RUN_SERVICE" \
    --member="serviceAccount:service-${PROJECT_NUMBER}@gcp-sa-iap.iam.gserviceaccount.com" \
    --role="roles/run.invoker" \
    --region="$REGION" \
    --project="$PROJECT_ID" || true

gcloud run services remove-iam-policy-binding "$CLOUD_RUN_SERVICE" \
    --member="allUsers" \
    --role="roles/run.invoker" \
    --region="$REGION" \
    --project="$PROJECT_ID" || true

gcloud run services update "$CLOUD_RUN_SERVICE" \
    --ingress internal-and-cloud-load-balancing \
    --region "$REGION" \
    --project "$PROJECT_ID"

# Disable services
gcloud services disable \
  iap.googleapis.com \
  cloudresourcemanager.googleapis.com \
  cloudidentity.googleapis.com \
  compute.googleapis.com

echo "Cleanup completed."
