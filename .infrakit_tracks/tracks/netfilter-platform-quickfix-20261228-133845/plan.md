# Quick-Fix Plan: netfilter-platform

## Requirement
Also allow TCP 9091, UDP 51414, TCP 8200, and TCP 2049 in the module-owned input chain (in addition to the currently allowed TCP 51414).

## Assumptions
- The currently allowed TCP 51414 remains allowed; new TCP default list is `[51414, 9091, 8200, 2049]`.
- UDP default list becomes `[51414]` (previously empty).
- Ports are accepted globally on all incoming interfaces in the module-owned `infrakit_input` chain via the existing `allowed_tcp_ports` / `allowed_udp_ports` variables and template branches.
- No new variables, resources, or outputs are required. The template already renders `tcp dport { ... } accept` and `udp dport { ... } accept` when the respective lists are non-empty.
- Changing the defaults changes the rendered ruleset hash (`ruleset_sha256`), triggering existing `validate_ruleset`, `apply_ruleset`, and `verify_docker_coexistence` resources on the next apply.

## Infrastructure Context

| Property | Value |
|----------|-------|
| **Track** | `netfilter-platform-quickfix-20261228-133845` |
| **Cloud Provider** | None (local host — Debian Linux) |
| **Module Directory** | `./modules/netfilter-platform` |
| **New or Update** | Amend existing |

## Input Variables Design

No new input variables. Existing variable defaults updated:

| Variable | Type | Required | Default | Description | Validation |
|----------|------|----------|---------|-------------|------------|
| `allowed_tcp_ports` | `list(number)` | no | `[51414, 9091, 8200, 2049]` | Explicitly opened TCP ports accepted globally on the module-owned input chain | Each integer 1–65535 (existing) |
| `allowed_udp_ports` | `list(number)` | no | `[51414]` | Explicitly opened UDP ports accepted globally on the module-owned input chain | Each integer 1–65535 (existing) |

## Resources to Provision

Provider schema verification: no new provider resources are introduced. Existing resources were previously verified against the Terraform Registry: `local_file` (`hashicorp/local ~> 2.9`: `filename`, `content`, `file_permission`, `directory_permission`) and `terraform_data` (built-in: `input`, `triggers_replace`, `output`, provisioners).

| # | Resource Type | Name | Key Arguments (verified) | Purpose |
|---|---------------|------|--------------------------|---------|
| 1 | `local_file` | `ruleset_candidate` (existing) | `content` from rendered template | Re-render ruleset with new TCP/UDP accept rules; hash change triggers re-apply |
| 2 | `terraform_data` | `validate_ruleset` (existing) | `triggers_replace.ruleset_sha256` | Validate updated ruleset with `nft -c -f` |
| 3 | `terraform_data` | `apply_ruleset` (existing) | `triggers_replace.ruleset_sha256` | Backup, install, atomically apply updated module table, rollback on failure |
| 4 | `terraform_data` | `verify_docker_coexistence` (existing) | `triggers_replace.ruleset_sha256` | Verify non-module table/chain structure unchanged after apply |

## Output Values Design

No new outputs; existing `allowed_ports` output will reflect the new defaults.

| Output | Source | Description |
|--------|--------|-------------|
| `allowed_ports` | `{ tcp = var.allowed_tcp_ports, udp = var.allowed_udp_ports }` | Effective explicitly opened TCP and UDP ports |

## Tagging & Security

- Required tags from `tagging-standard.md` remain N/A for local nftables/files; ruleset headers retain `managed-by=terraform`, `environment=prod`, and module metadata.
- Only explicitly requested ports are opened; default chain policy remains `drop` with log-and-drop catch-all.
- No secrets or credentials introduced; pessimistic provider pin (`~> 2.9`) and validation/rollback behavior unchanged.
- Existing non-module rulesets (including `torrent_opt` and Docker tables) are not modified.
