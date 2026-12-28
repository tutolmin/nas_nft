variable "wireguard_interface" {
  description = "Trusted WireGuard interface name allowed like loopback (default: mik). The effective trusted interface list always includes this interface and 'lo'."
  type        = string
  default     = "mik"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]{1,15}$", var.wireguard_interface))
    error_message = "wireguard_interface must be a valid Linux interface name (1-15 characters: letters, digits, underscore, dot, or hyphen)."
  }
}

variable "trusted_interfaces" {
  description = "Additional interfaces whose traffic is allowed like loopback. The effective trusted list is the deduplicated union of this list, wireguard_interface, and 'lo'."
  type        = list(string)
  default     = ["lo"]

  validation {
    condition     = alltrue([for iface in var.trusted_interfaces : can(regex("^[A-Za-z0-9_.-]{1,15}$", iface))])
    error_message = "Each trusted_interfaces entry must be a valid Linux interface name (1-15 characters: letters, digits, underscore, dot, or hyphen)."
  }
}

variable "base_policy" {
  description = "Default policy for the module-owned input base chain. Must be 'drop'. Output and forward traffic remain unrestricted and pre-existing base chains are never modified."
  type        = string
  default     = "drop"

  validation {
    condition     = var.base_policy == "drop"
    error_message = "base_policy must be 'drop'; module-owned filtering cannot be disabled or set to 'accept'."
  }
}

variable "allowed_tcp_ports" {
  description = "Explicitly opened TCP ports, accepted globally from all incoming interfaces on the module-owned input chain. Defaults to [51414, 9091, 8200, 2049]: 51414 Transmission peer, 9091 Transmission web UI, 8200 MiniDLNA HTTP, 2049 NFS server."
  type        = list(number)
  default     = [51414, 9091, 8200, 2049]

  validation {
    condition     = alltrue([for port in var.allowed_tcp_ports : port >= 1 && port <= 65535 && floor(port) == port])
    error_message = "Each allowed_tcp_ports entry must be an integer between 1 and 65535."
  }
}

variable "allowed_udp_ports" {
  description = "Explicitly opened UDP ports, accepted globally from all incoming interfaces on the module-owned input chain. Defaults to [51414, 1900]: 51414 Transmission peer, 1900 MiniDLNA SSDP/UPnP discovery."
  type        = list(number)
  default     = [51414, 1900]

  validation {
    condition     = alltrue([for port in var.allowed_udp_ports : port >= 1 && port <= 65535 && floor(port) == port])
    error_message = "Each allowed_udp_ports entry must be an integer between 1 and 65535."
  }
}

variable "allow_icmp" {
  description = "Whether to allow ICMP and ICMPv6 echo requests on trusted paths (trusted interfaces only). Defaults to false."
  type        = bool
  default     = false
}

variable "enable_persistence" {
  description = "Whether to manage the dedicated netfilter-persistent plugin that loads only the module-owned ruleset at boot. Defaults to true."
  type        = bool
  default     = true
}

variable "extra_nft_rules" {
  description = "Additional nftables rule expressions confined to the module-owned input chain. Must be single-line rule expressions without flush/delete/table/chain/ruleset keywords, braces, or semicolons. Empty by default."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for rule in var.extra_nft_rules :
      length(trimspace(rule)) > 0 &&
      !can(regex("(?i)\\b(flush|delete|table|chain|ruleset)\\b", rule)) &&
      !can(regex("[{}\\[\\]\\r\\n;]", rule))
    ])
    error_message = "Each extra_nft_rules entry must be a non-empty single-line nftables rule expression confined to the module-owned chain, and must not contain flush, delete, table, chain, ruleset, braces, brackets, semicolons, or newlines."
  }
}
