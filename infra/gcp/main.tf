terraform {
  required_version = ">= 1.9"
  required_providers {
    google = { source = "hashicorp/google", version = "~> 6.40" }
  }
}
variable "project_id" { type = string }
variable "region" {
  type    = string
  default = "us-central1"
}
variable "admin_cidr" {
  description = "Approved operator egress CIDR, e.g. your VPN address with /32."
  type        = string
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "Supply a restricted IPv4 CIDR."
  }
}
provider "google" {
  project = var.project_id
  region  = var.region
}
resource "google_project_service" "apis" {
  for_each           = toset(["compute.googleapis.com", "container.googleapis.com", "sqladmin.googleapis.com", "servicenetworking.googleapis.com", "iam.googleapis.com"])
  service            = each.key
  disable_on_destroy = false
}
resource "google_compute_network" "vpc" {
  name                    = "atlas-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.apis]
}
resource "google_compute_subnetwork" "gke" {
  name                     = "atlas-gke"
  ip_cidr_range            = "10.42.0.0/20"
  region                   = var.region
  network                  = google_compute_network.vpc.id
  private_ip_google_access = true
  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.44.0.0/16"
  }
  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.45.0.0/20"
  }
}
resource "google_compute_router" "nat" {
  name    = "atlas-router"
  region  = var.region
  network = google_compute_network.vpc.id
}
resource "google_compute_router_nat" "nat" {
  name                               = "atlas-egress"
  router                             = google_compute_router.nat.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}
resource "google_service_account" "nodes" {
  account_id   = "atlas-gke-nodes"
  display_name = "Atlas GKE nodes"
  depends_on   = [google_project_service.apis]
}
resource "google_project_iam_member" "node_service_agent" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}
resource "google_container_cluster" "gke" {
  name                     = "atlas-gke"
  location                 = var.region
  network                  = google_compute_network.vpc.id
  subnetwork               = google_compute_subnetwork.gke.id
  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = true
  datapath_provider        = "ADVANCED_DATAPATH"
  release_channel { channel = "REGULAR" }
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
    master_ipv4_cidr_block  = "172.16.0.0/28"
  }
  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = var.admin_cidr
      display_name = "approved-operator"
    }
  }
  workload_identity_config { workload_pool = "${var.project_id}.svc.id.goog" }
  depends_on = [google_project_service.apis]
}
resource "google_container_node_pool" "app" {
  name               = "atlas-workers"
  location           = var.region
  cluster            = google_container_cluster.gke.name
  initial_node_count = 1
  autoscaling {
    total_min_node_count = 2
    total_max_node_count = 6
  }
  node_config {
    machine_type    = "e2-standard-2"
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    workload_metadata_config { mode = "GKE_METADATA" }
    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }
  depends_on = [google_compute_router_nat.nat, google_project_iam_member.node_service_agent]
}
resource "google_compute_global_address" "sql_range" {
  name          = "atlas-private-services"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.vpc.id
}
resource "google_service_networking_connection" "private_sql" {
  network                 = google_compute_network.vpc.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.sql_range.name]
}
resource "google_sql_database_instance" "postgres" {
  name                = "atlas-market-postgres"
  region              = var.region
  database_version    = "POSTGRES_16"
  deletion_protection = true
  settings {
    tier              = "db-custom-2-7680"
    availability_type = "REGIONAL"
    disk_autoresize   = true
    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
    }
    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.vpc.id
      ssl_mode        = "ENCRYPTED_ONLY"
    }
  }
  depends_on = [google_service_networking_connection.private_sql]
}
resource "google_sql_database" "atlas" {
  name     = "releaseledger"
  instance = google_sql_database_instance.postgres.name
}
output "cluster_name" { value = google_container_cluster.gke.name }
output "database_private_ip" { value = google_sql_database_instance.postgres.private_ip_address }
