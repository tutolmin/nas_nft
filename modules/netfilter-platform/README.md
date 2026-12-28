# netfilter-platform

Terraform module that provisions a base nftables firewall platform on a local Debian host. It owns a dedicated `inet` nftables table (`infrakit_filter`) with an input base chain defaulting to `DROP`, permits established/related connections, loopback, a WireGuard interface (`mik` by default), explicitly configured TCP/UDP ports, and optional validated extra rules. It never flushes, deletes, or modifies Docker-managed or any other pre-existing rulesets.

The module also manages a dedicated netfilter-persistent plugin (`/usr/share/netfilter-persistent/plugins.d/80-infrakit-filter`) that loads only the module-owned ruleset at boot. Ruleset updates are staged, validated with `nft -c -f`, backed up, applied atomically to the module-owned table, and verified against a pre-apply snapshot of non-module table and chain structure.

## Usage

```hcl
module "netfilter_platform" {
  source = "../../modules/netfilter-platform"

  wireguard_interface = "mik"
  trusted_interfaces  = ["lo"]
  base_policy         = "drop"
  allowed_tcp_ports   = [51414, 9091, 8200, 2049]
  allowed_udp_ports   = [51414, 1900]
  allow_icmp          = false
  enable_persistence  = true
  extra_nft_rules     = []
}
```

All inputs have defaults; a minimal module call only needs `source`:

```hcl
module "netfilter_platform" {
  source = "../../modules/netfilter-platform"
}
```

## Inputs

| Name | Type | Required | Default | Description |
|------|------|----------|---------|-------------|
| `wireguard_interface` | `string` | no | `"mik"` | Trusted WireGuard interface name allowed like loopback. Always included in the effective trusted list. |
| `trusted_interfaces` | `list(string)` | no | `["lo"]` | Additional interfaces allowed like loopback. Effective list is the deduplicated union of this list, `wireguard_interface`, and `lo`. |
| `base_policy` | `string` | no | `"drop"` | Policy for the module-owned input base chain. Must be `"drop"`. |
| `allowed_tcp_ports` | `list(number)` | no | `[51414, 9091, 8200, 2049]` | Explicitly opened TCP ports accepted globally on all incoming interfaces in the module-owned input chain. Defaults: 51414 Transmission peer, 9091 Transmission web UI, 8200 MiniDLNA HTTP, 2049 NFS server. |
| `allowed_udp_ports` | `list(number)` | no | `[51414, 1900]` | Explicitly opened UDP ports accepted globally on all incoming interfaces in the module-owned input chain. Defaults: 51414 Transmission peer, 1900 MiniDLNA SSDP/UPnP discovery. |
| `allow_icmp` | `bool` | no | `false` | Allow ICMP and ICMPv6 echo requests on trusted paths (trusted interfaces). |
| `enable_persistence` | `bool` | no | `true` | Manage the dedicated netfilter-persistent boot plugin loading only the module-owned ruleset. |
| `extra_nft_rules` | `list(string)` | no | `[]` | Additional validated single-line nftables rule expressions confined to the module-owned input chain. |

### Default port rationale

| Protocol | Port | Service / purpose |
|----------|------|-------------------|
| TCP | `51414` | Transmission peer listening port (BitTorrent peer traffic) |
| TCP | `9091` | Transmission web/RPC interface |
| TCP | `8200` | MiniDLNA HTTP media server |
| TCP | `2049` | NFS server (NFSv3/v4 TCP traffic) |
| UDP | `51414` | Transmission peer listening port (BitTorrent peer traffic) |
| UDP | `1900` | MiniDLNA SSDP/UPnP discovery |

## Outputs

| Name | Description |
|------|-------------|
| `table_name` | Name of the module-owned nftables table (`inet infrakit_filter`). |
| `managed_chains` | List of nftables chains created and owned by this module (`["infrakit_input"]`). |
| `trusted_interfaces` | Effective sorted, deduplicated list of trusted interfaces. |
| `allowed_ports` | Effective explicitly opened TCP and UDP ports (TCP defaults to `[51414, 9091, 8200, 2049]`; UDP defaults to `[51414, 1900]`). |
| `persistence_enabled` | Whether the dedicated netfilter-persistent plugin is managed. |
| `docker_coexistence_verified` | Whether non-module (including Docker) nftables table and chain structure was verified unchanged after apply. |
| `ruleset_path` | Path where the module-owned ruleset file is written (`/etc/nftables.d/infrakit-filter.nft`). |

## Requirements

| Component | Constraint |
|-----------|------------|
| Terraform / OpenTofu | `>= 1.6, < 2.0` |
| Provider | `hashicorp/local ~> 2.9` |
| Built-in resource | `terraform_data` (`terraform.io/builtin/terraform`) |
| Host | Debian Linux with `nft` (nftables) and, for persistence, `netfilter-persistent`; local-exec commands require root privileges |

## Behavior and safety guarantees

- **Singleton per host**: this module manages a host-wide base firewall platform with fixed identifiers (`infrakit_filter` table, `infrakit_input` chain, `/etc/nftables.d/infrakit-filter.*` files, and the `80-infrakit-filter` plugin). Instantiate it at most once per host; multiple instances on the same host are not supported and would collide.
- **Input-only filtering**: the module creates only an `input` base chain in its own `infrakit_filter` table. It adds no `forward` or `output` base chains, so Docker forwarded traffic and host outbound traffic are unaffected.
- **No existing rulesets touched**: module files never contain `flush ruleset`, `iptables-restore`, or operations against Docker/other tables. The atomic ruleset file only declares and replaces its own table.
- **Persistence**: a dedicated plugin in `/usr/share/netfilter-persistent/plugins.d/80-infrakit-filter` handles `start` (`nft -f` the module file only), `flush` (delete only the module table), and `save` (no-op; the module file is the source of truth).
- **Validation and rollback**: rules are checked with `nft -c -f`, staged to `/etc/nftables.d/infrakit-filter.nft.new`, backed up to `/etc/nftables.d/infrakit-filter.nft.bak`, installed to `/etc/nftables.d/infrakit-filter.nft`, and applied atomically. If load fails, the previous module-owned ruleset is restored.
- **Docker coexistence check**: before apply, a hash snapshot of sorted non-module table and chain structure is saved to `/etc/nftables.d/infrakit-filter.docker-pre.sha256`; after apply it is compared and a mismatch fails the apply. On success `/etc/nftables.d/infrakit-filter.docker-coexistence` is written.
- **Blocked-traffic logging**: all traffic blocked by the module-owned input chain is logged to the kernel log, which systemd-journald records in the system journal. Invalid-state drops are logged with prefix `infrakit-input-invalid-drop: ` and the final catch-all log-and-drop rule uses prefix `infrakit-input-drop: ` (level `info`). Logging is **not rate-limited**, so every blocked packet is logged, and it applies only to the module-owned `infrakit_input` chain. Inspect logs with `journalctl -k -g 'infrakit-input'` (or `journalctl -k -f`). The chain policy remains `drop` as a safety net.
- **Destroy**: removes only the module-owned table and module-owned files/plugin; never flushes other tables.
- **Tagging/naming**: cloud tags do not apply to local nftables artifacts; ruleset file headers carry `managed-by=terraform`, `environment=prod`, and module metadata. nftables identifiers use snake_case (`infrakit_filter`, `infrakit_input`) for nft syntax while host file paths use kebab-case (`infrakit-filter.nft`).

## Validation

Run from the repository root (or module directory):

```bash
tofu -chdir=modules/netfilter-platform fmt -check
tofu -chdir=modules/netfilter-platform init -backend=false
tofu -chdir=modules/netfilter-platform validate
```
