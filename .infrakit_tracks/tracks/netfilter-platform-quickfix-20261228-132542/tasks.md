# Quick-Fix Tasks: netfilter-platform

**Track**: `netfilter-platform-quickfix-20261228-132542`
**Generated**: 2026-12-28
**Source Plan**: `.infrakit_tracks/tracks/netfilter-platform-quickfix-20261228-132542/plan.md`

## Phase 1: versions.tf
- [x] T1.1: Confirm `versions.tf` constraints remain unchanged (`>= 1.6, < 2.0`; `hashicorp/local ~> 2.9`)

## Phase 2: variables.tf
- [x] T2.1: Confirm no new input variables are needed (existing 8 variables unchanged)

## Phase 3: main.tf and templates
- [x] T3.1: Update `templates/ruleset.nft.tftpl` so the invalid-state drop rule logs and drops: `ct state invalid log prefix "infrakit-input-invalid-drop: " level info drop`
- [x] T3.2: Add a final explicit catch-all rule in `templates/ruleset.nft.tftpl` before closing `infrakit_input`: `log prefix "infrakit-input-drop: " level info drop`
- [x] T3.3: Confirm existing `terraform_data.validate_ruleset` and `terraform_data.apply_ruleset` trigger/re-apply on ruleset hash changes (no main.tf changes required)

## Phase 4: outputs.tf
- [x] T4.1: Confirm existing outputs remain valid and unchanged

## Phase 5: README.md
- [x] T5.1: Document that all blocked traffic in the module-owned input chain is logged to the kernel journal/system journal, including log prefixes and `journalctl -k -g 'infrakit-input'` verification
- [x] T5.2: Document that logging is not rate-limited and applies to the module-owned chain only
