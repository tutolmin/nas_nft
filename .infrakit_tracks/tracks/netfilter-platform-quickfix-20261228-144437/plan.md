# Quick-Fix Plan: netfilter-platform

## Requirement
Document in the specification why each default allowed port is opened (for example, TCP/UDP 51414 for Transmission, TCP 8200 for MiniDLNA), and keep the module documentation aligned.

## Assumptions
- Default TCP ports and their purposes:
  - `51414` — Transmission peer listening port (BitTorrent peer traffic).
  - `9091` — Transmission web/RPC interface.
  - `8200` — MiniDLNA HTTP media server interface.
  - `2049` — NFS server (NFSv3/v4 TCP traffic).
- Default UDP ports and their purposes:
  - `51414` — Transmission peer listening port (BitTorrent peer traffic).
  - `1900` — MiniDLNA SSDP/UPnP discovery (UDP multicast/unicast).
- No firewall behavior, defaults, variables' types, resources, or outputs change; this is a documentation/specification clarification only.
- The original specification's stale "no ports opened by default" statements are corrected to match the current default port lists while preserving the security rule that only explicitly configured ports are opened.

## Infrastructure Context

| Property | Value |
|----------|-------|
| **Track** | `netfilter-platform-quickfix-20261228-144437` |
| **Cloud Provider** | None (local host — Debian Linux) |
| **Module Directory** | `./modules/netfilter-platform` |
| **New or Update** | Amend existing |

## Input Variables Design

No new input variables and no default/type/validation changes. Existing `allowed_tcp_ports` and `allowed_udp_ports` descriptions will include the purpose of each default port.

| Variable | Type | Required | Default | Description | Validation |
|----------|------|----------|---------|-------------|------------|
| `allowed_tcp_ports` | `list(number)` | no | `[51414, 9091, 8200, 2049]` | Explicitly opened TCP ports: Transmission peer (51414), Transmission web UI (9091), MiniDLNA HTTP (8200), NFS server (2049) | Existing 1–65535 integer check |
| `allowed_udp_ports` | `list(number)` | no | `[51414, 1900]` | Explicitly opened UDP ports: Transmission peer (51414), MiniDLNA SSDP/UPnP discovery (1900) | Existing 1–65535 integer check |

## Resources to Provision

No provider resources are added, removed, or changed. Existing resources were previously verified against the Terraform Registry (`local_file` from `hashicorp/local ~> 2.9`: `filename`, `content`, `file_permission`, `directory_permission`; `terraform_data`: `input`, `triggers_replace`, `output`, provisioners). Ruleset content is unchanged, so no re-apply is required.

| # | Resource Type | Name | Key Arguments (verified) | Purpose |
|---|---------------|------|--------------------------|---------|
| 1 | `local_file` | `ruleset_candidate` (existing) | unchanged | No functional change |
| 2 | `local_file` | `persistence_plugin` (existing) | unchanged | No functional change |
| 3 | `terraform_data` | `validate_ruleset` (existing) | unchanged | No functional change |
| 4 | `terraform_data` | `apply_ruleset` (existing) | unchanged | No functional change |
| 5 | `terraform_data` | `verify_docker_coexistence` (existing) | unchanged | No functional change |

## Output Values Design

No new or changed outputs. Existing `allowed_ports` output remains unchanged.

| Output | Source | Description |
|--------|--------|-------------|
| `allowed_ports` | `{ tcp = var.allowed_tcp_ports, udp = var.allowed_udp_ports }` | Existing effective opened TCP/UDP ports |

## Tagging & Security

- Required cloud tags are N/A for local nftables artifacts; ruleset headers retain `managed-by=terraform`, `environment=prod`, and module metadata.
- Documentation clarifies that default ports are explicitly justified and that future openings should document their purpose; default chain policy remains `drop`.
- No secrets or credentials introduced; pessimistic provider pin (`~> 2.9`) and validation/rollback behavior unchanged.
- Existing non-module rulesets are not modified.
