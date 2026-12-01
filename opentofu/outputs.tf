output "hosts" {
  description = "Server name => address (input for the Ansible inventory)"
  value       = { for name, c in var.containers : name => "${var.network_prefix}.${c.host}" }
}

output "router" {
  description = "Address of the gateway router managed by Ansible"
  value       = local.gateway
}
