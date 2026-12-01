variable "proxmox_endpoint" {
  description = "Proxmox VE API URL"
  type        = string
}

variable "proxmox_node" {
  description = "Proxmox node that hosts the containers"
  type        = string
  default     = "pve"
}

variable "network_prefix" {
  description = "First three octets of the lab /24 network, e.g. 10.10.10"
  type        = string

  validation {
    condition     = can(regex("^\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}$", var.network_prefix))
    error_message = "Use three octets, without the last one (e.g. 10.10.10)."
  }
}

variable "gateway_host" {
  description = "Last octet of the gateway (the MikroTik router), also used as DNS"
  type        = number
  default     = 1
}

variable "bridge" {
  description = "Proxmox bridge for the containers"
  type        = string
  default     = "vmbr0"
}

variable "template_file_id" {
  description = "LXC template already downloaded on the node"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"
}

variable "datastore_id" {
  description = "Datastore for the root disks"
  type        = string
  default     = "local-lvm"
}

variable "ssh_public_key_path" {
  description = "Public key installed for root (the automation key used by Ansible)"
  type        = string
  default     = "~/.ssh/iac_lab.pub"
}

variable "containers" {
  description = "Containers to create: name => VM id and last octet of the address"
  type = map(object({
    vmid   = number
    host   = number
    memory = optional(number, 512)
  }))
}
