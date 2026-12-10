terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 4.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

variable "project_id" {
  default = "YOUR_GCP_PROJECT_ID"
}

variable "region" {
  default = "us-central1"
}

variable "cloud_run_service" {
  default = "cloud-run-service"
}

variable "custom_domain" {
  type        = string
  default     = ""
  description = "Custom domain you own (recommended for production) pointing to the reserved static IP. If left empty, falls back to <static_ip>.nip.io for quick demos only."
}

# Enable required APIs
resource "google_project_service" "enable_apis" {
  for_each = toset([
    "iap.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "cloudidentity.googleapis.com",
    "compute.googleapis.com"
  ])
  service = each.key
  disable_on_destroy = false
}

# Create Serverless NEG
resource "google_compute_region_network_endpoint_group" "serverless_neg" {
  name                  = "demo-iap-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region
  cloud_run {
    service = var.cloud_run_service
  }
}

# Create Backend Service
resource "google_compute_backend_service" "backend" {
  name        = "demo-iap-backend"
  protocol    = "HTTP"
  timeout_sec = 30

  backend {
    group = google_compute_region_network_endpoint_group.serverless_neg.id
  }
}

# Create URL Map
resource "google_compute_url_map" "url_map" {
  name            = "demo-iap-url-map"
  default_service = google_compute_backend_service.backend.id
}

# Reserve Static IP
resource "google_compute_global_address" "static_ip" {
  name = "demo-iap-ip"
}

# Create SSL Policy enforcing TLS 1.2+ with modern cipher suites
resource "google_compute_ssl_policy" "ssl_policy" {
  name            = "demo-iap-ssl-policy"
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"
}

# Create SSL Certificate
# SECURITY NOTE: nip.io is a third-party wildcard DNS service intended ONLY for
# quick demos and testing. For production deployments, set `var.custom_domain`
# to a domain you control and configure its DNS A record to point to the
# reserved static IP (`demo-iap-ip`).
resource "google_compute_managed_ssl_certificate" "ssl_cert" {
  name = "demo-iap-cert"
  managed {
    domains = [
      var.custom_domain != "" ? var.custom_domain : "${google_compute_global_address.static_ip.address}.nip.io"
    ]
  }
}

# Create HTTPS Proxy
resource "google_compute_target_https_proxy" "https_proxy" {
  name             = "demo-iap-http-proxy"
  url_map          = google_compute_url_map.url_map.id
  ssl_certificates = [google_compute_managed_ssl_certificate.ssl_cert.id]
  ssl_policy       = google_compute_ssl_policy.ssl_policy.id
}

# Create Forwarding Rule
resource "google_compute_global_forwarding_rule" "forwarding_rule" {
  name       = "demo-iap-forwarding-rule"
  target     = google_compute_target_https_proxy.https_proxy.id
  port_range = "443"
  ip_address = google_compute_global_address.static_ip.address
}

