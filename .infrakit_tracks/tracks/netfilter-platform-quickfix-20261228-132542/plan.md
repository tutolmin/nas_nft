# Quick-Fix Plan: netfilter-platform

## Requirement
Add a rule that logs all traffic blocked by the module-owned input chain into the system journal.

## Assumptions
- Systemd-journald captures kernel messages by default, so nftables `log` statements (kernel netfilter logging) appear in the system journal and can be queried with `journalctl -k`.
- Logging applies to the module-owned `infrakit_input` chain only; no new logging backend, file, or journal configuration is managed.
- Logging is not rate-limited, so every blocked packet is logged as requested; this may be noisy under traffic floods.
- Invalid-state drops are logged with prefix `infrakit-input-invalid-drop: ` and the final catch-all drop is logged with prefix `infrakit-input-drop: ` at level `info`; the chain policy remains `drop` as a safety net.
- No new input variables, resources, or outputs are required; changing the ruleset template changes `ruleset_sha256`, which triggers re-validation/re-apply through existing `terraform_data` resources.

## Infrastructure Context

| Property | Value |
|----------|-------|
| **Track** | `netfilter-platform-quickfix-20261228-132542` |
| **Cloud Provider** | None (local host — Debian Linux) |
| **Module Directory** | `./modules/netfilter-platform` |
| **New or Update** | Amend existing |

## Input Variables Design

No new input variables. Existing 8 variables remain unchanged.

## Resources to Provision

No new Terraform resources or providers. Existing provider (`hashicorp/local ~> 2.9`) and built-in `terraform_data` resources are reused.

| # | Resource Type | Name | Key Arguments (verified) | Purpose |
|---|---------------|------|--------------------------|---------|
| 1 | nftables ruleset template | `templates/ruleset.nft.tftpl` | Verified nftables syntax: `log prefix "<text>" level info drop` in a filter input chain | Log and drop invalid-state packets, plus log-and-drop all remaining unmatched input traffic |
| 2 | `terraform_data` | `validate_ruleset` (existing) | `triggers_replace.ruleset_sha256` from rendered template | Re-run `nft -c -f` when ruleset content changes |
| 3 | `terraform_data` | `apply_ruleset` (existing) | `triggers_replace.ruleset_sha256` from rendered template | Backup, install, atomically load updated module-owned table, rollback on failure |

## Output Values Design

No new outputs. Existing 7 outputs remain unchanged (`docker_coexistence_verified` continues to verify non-module table/chain structure).

## Tagging & Security

- Required tags from `tagging-standard.md` remain N/A for local nftables/files; headers retain `managed-by=terraform`, `environment=prod`, and module metadata.
- Logging rules preserve default-deny behavior: both paths still terminate with `drop`; no traffic is newly accepted.
- No secrets or credentials introduced; pessimistic provider pin (`~> 2.9`) unchanged; validation/atomic-apply/rollback behavior unchanged.
- Kernel journal capture requires systemd-journald (standard on Debian); verify with `journalctl -k -g 'infrakit-input'`.
