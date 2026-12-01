locals {
  gateway = "${var.network_prefix}.${var.gateway_host}"
}

# One container per entry of var.containers. for_each over a map (not count) keys every
# resource by name: removing one server from the map never renumbers or recreates the others.
resource "proxmox_virtual_environment_container" "ct" {
  for_each = var.containers

  node_name     = var.proxmox_node
  vm_id         = each.value.vmid
  description   = "Managed by OpenTofu"
  tags          = ["iac", "opentofu"]
  unprivileged  = true
  start_on_boot = true

  features {
    nesting = true # needed by systemd in Debian 13 containers
  }

  operating_system {
    template_file_id = var.template_file_id
    type             = "debian"
  }

  cpu {
    cores = 1
  }

  memory {
    dedicated = each.value.memory
    swap      = 512
  }

  disk {
    datastore_id = var.datastore_id
    size         = 8
  }

  network_interface {
    name   = "eth0"
    bridge = var.bridge
  }

  initialization {
    hostname = each.key

    ip_config {
      ipv4 {
        address = "${var.network_prefix}.${each.value.host}/24"
        gateway = local.gateway
      }
    }

    dns {
      servers = [local.gateway]
    }

    user_account {
      keys = [trimspace(file(pathexpand(var.ssh_public_key_path)))]
    }
  }
}
