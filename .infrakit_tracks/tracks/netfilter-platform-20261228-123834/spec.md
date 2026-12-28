# Specification: netfilter-platform

## Description
Provides a Terraform-managed base nftables firewall platform for a Debian host, integrating the system's nftables rules with Docker-added chains/rules and netfilter-persistent. The module creates an isolated, clearly owned nftables table/framework for restricting traffic by default, while guaranteeing that Docker's own chains and rules are preserved and that netfilter-persistent reloads do not break Docker networking. It provides extension points for adding future restrictive rules and explicitly configured allowances.

## Cloud Provider
**Provider**: None (local host — Debian Linux)
**Service**: nftables (Linux netfilter), netfilter-persistent, Docker coexistence

## Project Type
Greenfield (Create new)

## How It Should Work
The module provisions a dedicated managed nftables table on the local host with an `inet` family base chain using a default `DROP` policy for restricting input traffic only; output and forward traffic remain unrestricted, and pre-existing base chains are never modified. Established/related connections are accepted, invalid packets are dropped, and loopback plus the WireGuard interface (`mik` by default) are treated as trusted interfaces with traffic allowed just like loopback.

Docker-managed chains and rules (created by Docker's iptables-nft integration) and any other pre-existing rulesets must remain completely untouched: the module never flushes, deletes, or rewrites existing tables/rules created by Docker or any other component. All module rules live exclusively in module-owned, dedicated nftables tables. Persistence is implemented by loading only the module-owned ruleset snippet (recreating/updating only the module's own table) via netfilter-persistent, never via `flush ruleset` or any full-ruleset restoration. Boot ordering with Docker is handled safely so the module's load neither races with nor overwrites Docker's rules. The module optionally installs/enables netfilter-persistent boot configuration and exposes variables for explicitly opening TCP/UDP ports and appending future restrictive/allow rules. Ruleset changes are validated with `nft -c -f` before being loaded atomically from the module-owned file, with backup of the previous module-owned ruleset for rollback on failure.

By default, only the trusted-interface/established/related traffic and the explicitly documented service ports are allowed; all other input traffic remains logged and dropped. Default allowed ports and their purposes:
- TCP `51414` — Transmission peer listening port (BitTorrent peer traffic).
- TCP `9091` — Transmission web/RPC interface.
- TCP `8200` — MiniDLNA HTTP media server interface.
- TCP `2049` — NFS server (NFSv3/v4 TCP traffic).
- UDP `51414` — Transmission peer listening port (BitTorrent peer traffic).
- UDP `1900` — MiniDLNA SSDP/UPnP discovery.

## User Inputs (Parameters)
| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `wireguard_interface` | `string` | no | `"mik"` | Trusted WireGuard interface name allowed like loopback |
| `trusted_interfaces` | `list(string)` | no | `["lo"]` | Additional interfaces whose traffic is allowed like loopback; effective list is the deduplicated union of this and `wireguard_interface` (and `lo` is always included) |
| `base_policy` | `string` | no | `"drop"` | Default policy for the module-managed input base chain; must be `"drop"` (validated, never `"accept"`). Output and forward traffic are unrestricted and pre-existing base chains are never modified |
| `allowed_tcp_ports` | `list(number)` | no | `[51414, 9091, 8200, 2049]` | Explicitly opened TCP ports, accepted globally from all incoming interfaces on the module-owned input chain. Defaults: 51414 Transmission peer, 9091 Transmission web UI, 8200 MiniDLNA HTTP, 2049 NFS server |
| `allowed_udp_ports` | `list(number)` | no | `[51414, 1900]` | Explicitly opened UDP ports, accepted globally from all incoming interfaces on the module-owned input chain. Defaults: 51414 Transmission peer, 1900 MiniDLNA SSDP/UPnP discovery |
| `allow_icmp` | `bool` | no | `false` | Whether to allow ICMP echo on trusted paths |
| `enable_persistence` | `bool` | no | `true` | Whether to manage netfilter-persistent boot loading |
| `extra_nft_rules` | `list(string)` | no | `[]` | Additional nftables rule expressions confined to the module-owned table/chain for future restrictions/allows; validated to reject `flush`/delete on base chains or existing rulesets |

## Expected Outputs (Status)
| Field | Type | Description |
|-------|------|-------------|
| `table_name` | `string` | Name of the managed nftables table (e.g. `inet infrakit_filter`) |
| `managed_chains` | `list(string)` | List of chains created/owned by the module |
| `trusted_interfaces` | `list(string)` | Effective list of trusted interfaces (`lo`, `mik`, etc.) |
| `allowed_ports` | `object({tcp=list(number), udp=list(number)})` | Effective opened TCP/UDP ports (defaults: TCP `[51414, 9091, 8200, 2049]`, UDP `[51414, 1900]`) |
| `persistence_enabled` | `bool` | Whether netfilter-persistent boot loading is configured |
| `docker_coexistence_verified` | `bool` | Whether Docker rules/chains were detected and preserved |
| `ruleset_path` | `string` | Path where the managed nftables ruleset file is written |

## Security Requirements
- Default DROP policy on the module-owned input base chain only, with `base_policy` validated to prevent `accept`; output and forward chains remain unrestricted
- Never modify pre-existing base chains (Docker or other components); restriction is done only via module-owned input filtering
- Allow established/related connections and drop invalid packets
- Allow loopback (`lo`) traffic
- Allow WireGuard traffic on the `mik` interface (configurable via `wireguard_interface`) just like loopback
- Never touch any existing ruleset created by Docker or any other component; all module rules live in module-owned tables
- Persistent rules loaded at boot using module-owned snippets only, without `flush ruleset` or clobbering Docker-created rules
- No ports opened unless explicitly configured via `allowed_tcp_ports` / `allowed_udp_ports` (including the documented defaults); configured ports are accepted globally across all incoming interfaces (caller is responsible for intentionally exposing them), and each default port's purpose is documented above
- No hardcoded secrets or credentials

## Configuration Constraints
- Targets a single local Debian host with nftables and netfilter-persistent installed
- Naming exception: nftables table/chain identifiers use snake_case (e.g. `infrakit_filter`) due to nftables identifier syntax, while host-side file names/paths (e.g. `/etc/nftables.d/infrakit-filter.nft`) follow the project kebab-case convention
- Module must never flush or delete Docker-owned (or any other pre-existing) tables/chains; it only manages its own dedicated tables
- Module-managed rules live in their own dedicated table(s) so they coexist with Docker and other firewalls
- Module hooks only the `input` base chain; no `forward` or `output` base chains are added, so Docker forwarded traffic and host outbound traffic are not restricted
- Persistence loads only module-owned ruleset files; no `flush ruleset` anywhere in managed files
- Ruleset is syntax/semantics checked with `nft -c -f` before apply and loaded atomically via a single `nft -f` of the module-owned file
- Previous module-owned ruleset is backed up and restored if apply fails; rollback never affects non-module tables
- `base_policy` only accepts `drop`
- Effective trusted interfaces = deduplicated union of `trusted_interfaces`, `[wireguard_interface]`, and `lo`; `wireguard_interface` is always trusted regardless of `trusted_interfaces` value
- Docker coexistence is always enforced (not toggleable); `extra_nft_rules` entries are validated and must not contain `flush` or delete operations on base chains or existing rulesets
- `extra_nft_rules` may only append rule expressions inside the module-owned table/chain
- Changes to netfilter-persistent must preserve Docker rules when reloading rulesets

## Acceptance Criteria
- [ ] Caller can use module with default variables only (only documented default ports opened, `lo` and `mik` trusted)
- [ ] Default DROP policy enforced on the module-owned input base chain; output and forward remain unrestricted; `accept` rejected by validation
- [ ] Pre-existing base chains (Docker or other) are never modified
- [ ] Docker forwarded traffic and host outbound traffic are unaffected by the module
- [ ] Established/related accepted and invalid packets dropped
- [ ] WireGuard traffic on `mik` allowed like loopback
- [ ] Docker-managed chains/rules remain intact after module apply and after netfilter-persistent reload
- [ ] netfilter-persistent configuration loads module rules at boot without clobbering Docker rules
- [ ] All inputs and outputs above are implemented and documented
- [ ] No hardcoded secrets anywhere
- [ ] Ruleset validated with `nft -c -f` and applied atomically; failed apply restores previous module-owned ruleset without touching other tables
- [ ] Errors are clearly surfaced via Terraform validation and apply output

## Out of Scope
- Managing the underlying WireGuard tunnel configuration or peers
- Managing Docker installation or Docker network configuration
- Providing per-service firewall rules beyond the configurable port lists and `extra_nft_rules`
- Cloud resources or remote hosts
