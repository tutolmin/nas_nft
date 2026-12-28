output "table_name" {
  description = "Name of the module-owned nftables table (family and table identifier)."
  value       = local.table_name
}

output "managed_chains" {
  description = "List of nftables chains created and owned by this module."
  value       = local.managed_chains
}

output "trusted_interfaces" {
  description = "Effective sorted, deduplicated list of trusted interfaces (union of trusted_interfaces, wireguard_interface, and lo)."
  value       = local.effective_trusted_interfaces
}

output "allowed_ports" {
  description = "Effective explicitly opened TCP and UDP ports (TCP defaults to [51414, 9091, 8200, 2049]; UDP defaults to [51414, 1900])."
  value = {
    tcp = var.allowed_tcp_ports
    udp = var.allowed_udp_ports
  }
}

output "persistence_enabled" {
  description = "Whether the dedicated netfilter-persistent boot plugin is managed by this module."
  value       = var.enable_persistence
}

output "docker_coexistence_verified" {
  description = "Whether non-module (including Docker) nftables table and chain structure was verified unchanged after apply."
  value       = terraform_data.verify_docker_coexistence.output == "verified"
}

output "ruleset_path" {
  description = "Path where the module-owned nftables ruleset file is written."
  value       = local.ruleset_path
}
