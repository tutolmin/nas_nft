# Implementation Tasks: netfilter-platform

**Track**: `netfilter-platform-20261228-123834`
**Generated**: 2026-12-28
**Source Plan**: `.infrakit_tracks/tracks/netfilter-platform-20261228-123834/plan.md`

## Phase 1: versions.tf
- [x] T1.1: Write `terraform {}` block with `required_version = ">= 1.6, < 2.0"` from plan.md
- [x] T1.2: Write `required_providers {}` block with `local = { source = "hashicorp/local", version = "~> 2.9" }` from plan.md

## Phase 2: variables.tf
- [x] T2.1: Declare variable `wireguard_interface` (type: `string`, required: no, default: `"mik"`) with description and interface-name validation
- [x] T2.2: Declare variable `trusted_interfaces` (type: `list(string)`, required: no, default: `["lo"]`) with description and per-entry interface-name validation
- [x] T2.3: Declare variable `base_policy` (type: `string`, required: no, default: `"drop"`) with description and validation allowing only `"drop"`
- [x] T2.4: Declare variable `allowed_tcp_ports` (type: `list(number)`, required: no, default: `[]`) with description and port 1–65535 integer validation
- [x] T2.5: Declare variable `allowed_udp_ports` (type: `list(number)`, required: no, default: `[]`) with description and port 1–65535 integer validation
- [x] T2.6: Declare variable `allow_icmp` (type: `bool`, required: no, default: `false`) with description
- [x] T2.7: Declare variable `enable_persistence` (type: `bool`, required: no, default: `true`) with description
- [x] T2.8: Declare variable `extra_nft_rules` (type: `list(string)`, required: no, default: `[]`) with description and validation rejecting `flush`/delete/table/chain declarations and out-of-scope references

## Phase 3: main.tf and templates
- [x] T3.1: Create `templates/ruleset.nft.tftpl` rendering `inet infrakit_filter` table with module-owned input chain, policy `drop`, established/related accept, invalid drop, trusted-interface accept (effective union of `trusted_interfaces`, `wireguard_interface`, `lo`), optional ICMP echo on trusted paths, allowed TCP/UDP port accepts, validated `extra_nft_rules` inside module chain, metadata comments, and no `flush ruleset`
- [x] T3.2: Create `templates/netfilter-persistent-plugin.sh.tftpl` implementing `start` (`nft -f /etc/nftables.d/infrakit-filter.nft` only), `flush` (delete only module table), `save` (no-op preserving module file), returning proper exit codes
- [x] T3.3: Define locals in `main.tf`: `table_name`, `managed_chains`, `effective_trusted_interfaces`, `ruleset_path`, `ruleset_candidate_path`, `plugin_path`, rendered ruleset/plugin contents via `templatefile`
- [x] T3.4: Write `local_file` `ruleset_candidate` resource (filename = staged candidate path, content = rendered ruleset, file_permission `0644`)
- [x] T3.5: Write `local_file` `persistence_plugin` resource with `count = var.enable_persistence ? 1 : 0`, filename `/usr/share/netfilter-persistent/plugins.d/80-infrakit-filter`, content = rendered plugin, file_permission `0755`
- [x] T3.6: Write `terraform_data` `validate_ruleset` resource with `triggers_replace` on candidate hash and local-exec provisioner running `nft -c -f <candidate>`
- [x] T3.7: Write `terraform_data` `apply_ruleset` resource with `triggers_replace` on candidate hash/persistence flag/plugin hash, depends on validation and plugin, local-exec apply script: backup current module ruleset, re-validate, install final ruleset, atomically load only module table with `nft -f`, reload persistence plugin if enabled, rollback module-owned file/ruleset on failure without touching non-module tables
- [x] T3.8: Write `terraform_data` `verify_docker_coexistence` resource with local-exec script snapshotting non-module/Docker tables before/after apply and writing verification marker read for output; handles insufficient permissions gracefully
- [x] T3.9: Add destroy-time `local-exec` handling to remove only module-owned table and module-owned persistence plugin file, never flushing other tables
- [x] T3.10: Ensure local-exec commands run with required root privileges (document/support sudo wrapper) and never invoke `flush ruleset` or touch Docker/existing rulesets

## Phase 4: outputs.tf
- [x] T4.1: Declare output `table_name` sourced from `local.table_name` with description
- [x] T4.2: Declare output `managed_chains` sourced from `local.managed_chains` with description
- [x] T4.3: Declare output `trusted_interfaces` sourced from `local.effective_trusted_interfaces` with description
- [x] T4.4: Declare output `allowed_ports` sourced from `{ tcp = var.allowed_tcp_ports, udp = var.allowed_udp_ports }` with description
- [x] T4.5: Declare output `persistence_enabled` sourced from `var.enable_persistence` with description
- [x] T4.6: Declare output `docker_coexistence_verified` sourced from verification marker (e.g. `local_file` data source read) with description
- [x] T4.7: Declare output `ruleset_path` sourced from `local.ruleset_path` with description

## Phase 5: README.md
- [x] T5.1: Document all input variables in a table (name, type, required, default, description) including `wireguard_interface`, `trusted_interfaces`, `base_policy`, `allowed_tcp_ports`, `allowed_udp_ports`, `allow_icmp`, `enable_persistence`, `extra_nft_rules`
- [x] T5.2: Document all output values in a table (name, description) including `table_name`, `managed_chains`, `trusted_interfaces`, `allowed_ports`, `persistence_enabled`, `docker_coexistence_verified`, `ruleset_path`
- [x] T5.3: Add a usage example showing the module call with all required variables (none mandatory; show defaults and example optional config), prerequisites (Debian, nftables, netfilter-persistent, Docker untouched), and coexistence/rendering/rollback behavior
