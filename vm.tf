terraform {
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
  #Bucket name is passed dynamically via `terraform init -backend-config="bucket=${TF_BACKEND_BUCKET}"`
  backend "gcs" {
    prefix = "terraform/state"
  }
}
variable "gcp_project_id" {
  type        = string
  description = "Target GCP Project ID passed via TF_VAR_gcp_project_id"
}

variable "region" {
  type        = string
  default     = "asia-south1"
  description = "GCP region"
}

variable "zone" {
  type        = string
  default     = "asia-south1-a"
  description = "GCP zone for the VM instance"
}

variable "vm_name" {
  type        = string
  default     = "wif-test-vm"
  description = "Name of the Compute Engine VM"
}

provider "google" {
  project = var.gcp_project_id
  region  = var.region
}

resource "google_compute_instance" "default" {
  name         = var.vm_name
  machine_type = "e2-medium"
  zone         = var.zone
  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-11"
    }
  }
  network_interface {
    network = "default"
    access_config {}
  }
}

output "instance_ip" {
  value       = google_compute_instance.default.network_interface[0].access_config[0].nat_ip
  description = "The external IP address of the VM instance"
}
