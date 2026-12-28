# Quick-Fix Plan: netfilter-platform

## Requirement
Also allow UDP port 1900 in the module-owned input chain, in addition to the currently allowed UDP 51414.

## Assumptions
- UDP 1900 is added to the default `allowed_udp_ports` list: `[51414, 1900]`.
- Existing TCP defaults `[51414, 9091, 8200, 2049]` remain unchanged.
- Like existing allowed ports, UDP 1900 is accepted globally on all incoming interfaces via the existing template branch (`udp dport { ... } accept`).
- No new variables, resources, or outputs are required. The ruleset hash change triggers the existing validate/apply/verify resources on the next apply.

## Infrastructure Context

| Property | Value |
|----------|-------|
| **Track** | `netfilter-platform-quickfix-20261228-135021` |
| **Cloud Provider** | None (local host — Debian Linux) |
| **Module Directory** | `./modules/netfilter-platform` |
| **New or Update** | Amend existing |

## Input Variables Design

No new input variables. Existing variable default updated:

| Variable | Type | Required | Default | Description | Validation |
|----------|------|----------|---------|-------------|------------|
| `allowed_udp_ports` | `list(number)` | no | `[51414, 1900]` | Explicitly opened UDP ports accepted globally on the module-owned input chain | Each integer 1–65535 (existing) |

## Resources to Provision

No new provider resources or providers are introduced. Existing resources were previously verified against the Terraform Registry (`local_file` from `hashicorp/local ~> 2.9`: `filename`, `content`, `file_permission`, `directory_permission`; `terraform_data`: `input`, `triggers_replace`, `output`, provisioners):

| # | Resource Type | Name | Key Arguments (verified) | Purpose |
|---|---------------|------|--------------------------|---------|
| 1 | `local_file` | `ruleset_candidate` (existing) | `content` from rendered template | Re-render ruleset with UDP 1900 accept; hash change triggers re-apply |
| 2 | `terraform_data` | `validate_ruleset` (existing) | `triggers_replace.ruleset_sha256` | Validate updated ruleset with `nft -c -f` |
| 3 | `terraform_data` | `apply_ruleset` (existing) | `triggers_replace.ruleset_sha256` | Backup, install, atomically apply module-owned table with rollback |
| 4 | `terraform_data` | `verify_docker_coexistence` (existing) | `triggers_replace.ruleset_sha256` | Confirm non-module tables/chains unchanged after apply |

## Output Values Design

No new outputs; existing `allowed_ports` output reflects the updated UDP default.

| Output | Source | Description |
|--------|--------|-------------|
| `allowed_ports` | `{ tcp = var.allowed_tcp_ports, udp = var.allowed_udp_ports }` | Effective explicitly opened TCP and UDP ports (UDP default now includes 1900) |

## Tagging & Security

- Required cloud tags are N/A for local nftables artifacts; ruleset headers retain `managed-by=terraform`, `environment=prod`, and module metadata.
- Only the explicitly requested UDP port 1900 is added; default chain policy remains `drop` with log-and-drop catch-all.
- No secrets or credentials introduced; pessimistic provider pin (`~> 2.9`) and validation/rollback behavior unchanged.
- Existing non-module rulesets (Docker, `torrent_opt`, etc.) are not modified.
