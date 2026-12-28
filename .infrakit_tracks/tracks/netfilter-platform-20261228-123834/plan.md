# Implementation Plan: netfilter-platform

## Summary
Provision a Terraform-managed nftables firewall platform on the local Debian host. The module owns a dedicated `inet` table (`infrakit_filter`) with an input base chain defaulting to `DROP`, allows established/related, loopback, the WireGuard interface (`mik` default), explicitly configured TCP/UDP ports, and optional validated `extra_nft_rules`. It never modifies Docker or other pre-existing rulesets. A dedicated netfilter-persistent plugin loads only the module-owned ruleset at boot. Ruleset changes are staged, validated with `nft -c -f`, applied atomically with backup/rollback, and Docker coexistence is verified.

## Infrastructure Context

| Property | Value |
|----------|-------|
| **Track** | `netfilter-platform-20261228-123834` |
| **Cloud Provider** | None (local host — Debian Linux) |
| **Module Directory** | `./modules/netfilter-platform` |

## Tech Stack

| Component | Version |
|-----------|---------|
| Terraform | `>= 1.6, < 2.0` |
| Provider | `hashicorp/local ~> 2.9` |
| Built-in resource | `terraform_data` (no provider required; used for local-exec validation/apply steps) |
| Host components | nftables (`nft`), netfilter-persistent (`/usr/share/netfilter-persistent/plugins.d/`), Docker (iptables-nft integration; untouched) |

## File Structure

```text
modules/netfilter-platform/
├── main.tf          # Locals, local_file resources, render templates, terraform_data apply/verify steps
├── variables.tf     # Input variable declarations
├── outputs.tf       # Output value declarations
├── versions.tf      # Required providers and Terraform version
├── templates/
│   ├── ruleset.nft.tftpl          # Module-owned nftables table/chain rules
│   └── netfilter-persistent-plugin.sh.tftpl  # Plugin loading only module table
└── README.md        # Usage documentation
```

## Input Variables Design

| Variable | Type | Required | Default | Description | Validation |
|----------|------|----------|---------|-------------|------------|
| `wireguard_interface` | `string` | no | `"mik"` | Trusted WireGuard interface name allowed like loopback | Non-empty, valid Linux interface name pattern; safe characters only |
| `trusted_interfaces` | `list(string)` | no | `["lo"]` | Additional trusted interfaces; effective list also unions `wireguard_interface` and `lo` | Each entry non-empty and safe interface name |
| `base_policy` | `string` | no | `"drop"` | Policy for module-owned input base chain | Must equal `"drop"`; rejects `"accept"` |
| `allowed_tcp_ports` | `list(number)` | no | `[]` | Explicitly opened TCP ports accepted globally on module input chain | Each port integer 1–65535 |
| `allowed_udp_ports` | `list(number)` | no | `[]` | Explicitly opened UDP ports accepted globally on module input chain | Each port integer 1–65535 |
| `allow_icmp` | `bool` | no | `false` | Allow ICMP echo on trusted paths | — |
| `enable_persistence` | `bool` | no | `true` | Manage netfilter-persistent boot loading via dedicated plugin | — |
| `extra_nft_rules` | `list(string)` | no | `[]` | Additional rule expressions confined to module-owned table/chain | Reject `flush`, delete, table/chain declarations; reject references outside module table/chain/input chain; non-empty rule text |

### Variable → Resource/Artifact Mapping

| Variable | Resource/Artifact | Argument Path / Usage |
|----------|-------------------|-----------------------|
| `wireguard_interface` | `local_file.ruleset_candidate` (rendered ruleset) | Effective trusted interface set in template input |
| `trusted_interfaces` | `local_file.ruleset_candidate` | Effective trusted interface set (union with `wireguard_interface` and `lo`) |
| `base_policy` | `local_file.ruleset_candidate` | Base chain policy (`drop` only) |
| `allowed_tcp_ports` | `local_file.ruleset_candidate` | Input chain `tcp dport { ... } accept` rules |
| `allowed_udp_ports` | `local_file.ruleset_candidate` | Input chain `udp dport { ... } accept` rules |
| `allow_icmp` | `local_file.ruleset_candidate` | Optional `icmp type echo-request accept` on trusted paths |
| `enable_persistence` | `local_file.persistence_plugin` + `terraform_data.apply_ruleset` | Conditional plugin creation/removal and reload |
| `extra_nft_rules` | `local_file.ruleset_candidate` | Appended inside module-owned input chain only |

## Resources to Provision

| # | Resource Type | Name | Arguments | Purpose |
|---|---------------|------|-----------|---------|
| 1 | `local_file` | `ruleset_candidate` | `filename` = staged candidate path (e.g. `/etc/nftables.d/infrakit-filter.nft.new`), `content` = rendered ruleset, `file_permission` `0644` | Render module-owned nftables ruleset without altering live rules |
| 2 | `local_file` | `persistence_plugin` | `count = var.enable_persistence ? 1 : 0`; `filename` = `/usr/share/netfilter-persistent/plugins.d/80-infrakit-filter`; `content` = rendered plugin; `file_permission` `0755` | Dedicated netfilter-persistent plugin: `start` loads only module file with `nft -f` (no flush ruleset), `flush` deletes only module table, `save` is a no-op preserving module file |
| 3 | `terraform_data` | `validate_ruleset` | `triggers_replace = sha256(local_file.ruleset_candidate.content)`; `provisioner "local-exec"` runs `nft -c -f <candidate>` | Validate syntax/semantics before any live change; fails apply without touching live rules |
| 4 | `terraform_data` | `apply_ruleset` | `triggers_replace` includes candidate hash, persistence flag, plugin hash; depends on validate + plugin; `provisioner "local-exec"` runs apply script | Backup current module ruleset file, `nft -c -f` candidate, install candidate to `/etc/nftables.d/infrakit-filter.nft`, atomically replace only module table via `nft -f` (delete/recreate module table only), reload persistence plugin if enabled; on failure restore previous module file/ruleset without touching non-module tables |
| 5 | `terraform_data` | `verify_docker_coexistence` | Triggered after apply; `provisioner "local-exec"` snapshots Docker-related tables/chains (`nft list tables` / `nft list table ...` for non-module tables) before/after and writes verification marker file | Verify Docker rules/chains remain intact; marker read by output via `local_file` data source |

### Lifecycle / Destroy Handling
- On destroy, run a destroy-time `local-exec` that removes only the module-owned table (`nft delete table inet infrakit_filter` if present) and removes/disables only the module-owned persistence plugin file; never flush other tables.
- Same script rollback path ensures previous module-owned ruleset restored on failed apply.

## Output Values Design

| Output | Source | Description |
|--------|--------|-------------|
| `table_name` | `local.table_name` (`"inet infrakit_filter"`) | Name of the managed nftables table |
| `managed_chains` | `local.managed_chains` (e.g. `["infrakit_input"]`) | List of chains created/owned by module |
| `trusted_interfaces` | `local.effective_trusted_interfaces` (sorted unique union of `trusted_interfaces`, `wireguard_interface`, `lo`) | Effective trusted interfaces |
| `allowed_ports` | `{ tcp = var.allowed_tcp_ports, udp = var.allowed_udp_ports }` | Effective opened TCP/UDP ports (empty by default) |
| `persistence_enabled` | `var.enable_persistence` | Whether netfilter-persistent plugin is managed |
| `docker_coexistence_verified` | `tonumber(data.local_file.docker_marker.content) == 1` or file marker read from verification step | Whether Docker rules/chains were detected and preserved |
| `ruleset_path` | `local.ruleset_path` (`/etc/nftables.d/infrakit-filter.nft`) | Final path of module-owned ruleset file |

## Tagging Strategy

Local Linux/nftables resources do not support cloud provider tags. Tagging standard is honored by:
- Embedding metadata comments in generated ruleset header (`managed-by=terraform`, `environment=prod`, module/track identifier) without altering ruleset semantics.
- Documenting in README that no cloud tags apply to local artifacts, and that local file ownership/naming follows project conventions.
- Never adding unmanaged tags/fields to Docker or other existing rules.

## Implementation Phases

1. **versions.tf** — Declare `required_version = ">= 1.6, < 2.0"` and `required_providers` with `local = { source = "hashicorp/local", version = "~> 2.9" }` (built-in `terraform_data` requires no provider declaration).
2. **variables.tf** — Declare all 8 input variables with explicit types, defaults, descriptions, and validations (including `base_policy == "drop"`, port ranges, interface name pattern, and destructive-rule rejection for `extra_nft_rules`).
3. **main.tf** — Define locals (table/chain names, paths, effective trusted interface union, ruleset content via `templatefile`), `local_file` resources for staged ruleset and persistence plugin, `terraform_data` validate/apply/verify resources with local-exec scripts implementing backup, `nft -c -f`, atomic module-table load, rollback, and Docker coexistence checks.
4. **outputs.tf** — Declare all 7 outputs with descriptions, sourced from locals/resources/verification marker.
5. **README.md** — Document inputs, outputs, usage example, prerequisites (Debian, nftables, netfilter-persistent, Docker untouched), coexistence/rollback behavior.

## Constraints from coding-style.md

- File separation: resources in `main.tf`, variables in `variables.tf`, outputs in `outputs.tf`, provider/version constraints in `versions.tf`; one module per directory
- All variables require explicit `type` and `description`; all outputs require `description`
- Pessimistic provider constraint (`~>`) for `hashicorp/local`; `required_version` bounded `< 2.0`
- **Never** hardcode secrets, passwords, or API keys
- Never modify or flush existing Docker/other rulesets; module-owned table only
- No public network access defaults: `allowed_tcp_ports`/`allowed_udp_ports` empty by default; `base_policy` validated to `drop`
- Note: `.infrakit/coding-style.md` still contains template placeholders (`[TERRAFORM_VERSION]`, `[PROJECT_NAME]`, `[BACKEND_TYPE]`, etc.); plan follows the universal standards above (Terraform >= 1.6 per template example) until `/infrakit:setup-coding-style` is run

## Notes

### Known Challenges
- Local-exec provisioners run only on create/replace; all rule-affecting inputs must be included in `triggers_replace` hashes so changes re-run validation/apply.
- `verify_docker_coexistence` must not itself require root if Docker tables not readable; handle permission/graceful failure and surface clearly.
- netfilter-persistent plugin path is `/usr/share/netfilter-persistent/plugins.d/` per Debian man page; plugin naming must order predictably without modifying other plugins.
- Terraform `local_file` writes candidate file before validation; ensure validation failure does not move candidate over live file and never touches non-module tables.
- `nft` commands require root privileges; document/ensure local-exec runs with sufficient permissions (or configurable `sudo` wrapper in apply script).

### Design Decisions
- Use built-in `terraform_data` instead of `null_resource` (recommended for Terraform >= 1.4).
- Use `hashicorp/local ~> 2.9` for deterministic file rendering with permissions.
- Dedicated `/usr/share/netfilter-persistent/plugins.d/80-infrakit-filter` plugin only loads/deletes module-owned file/table; never invokes `nft flush ruleset` or `iptables-restore`.
- Restrict module to `input` hook only; no `forward`/`output` chains created so Docker routing and host outbound connectivity are unaffected.
- Table/chain identifiers use snake_case (`infrakit_filter`, `infrakit_input`) due to nftables syntax; file paths use kebab-case (`/etc/nftables.d/infrakit-filter.nft`).
