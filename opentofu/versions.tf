terraform {
  required_version = ">= 1.8"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.114.0"
    }
  }
}

# The API token is read from the environment (PROXMOX_VE_API_TOKEN), never from a file in the repo.
# TLS is verified: the Proxmox CA must be trusted by the control node.
provider "proxmox" {
  endpoint = var.proxmox_endpoint
}
