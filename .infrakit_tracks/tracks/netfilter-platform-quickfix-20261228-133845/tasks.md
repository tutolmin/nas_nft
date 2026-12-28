# Quick-Fix Tasks: netfilter-platform

**Track**: `netfilter-platform-quickfix-20261228-133845`
**Generated**: 2026-12-28
**Source Plan**: `.infrakit_tracks/tracks/netfilter-platform-quickfix-20261228-133845/plan.md`

## Phase 1: versions.tf
- [x] T1.1: Confirm `versions.tf` constraints remain unchanged (`>= 1.6, < 2.0`; `hashicorp/local ~> 2.9`)

## Phase 2: variables.tf
- [x] T2.1: Update `allowed_tcp_ports` default to `[51414, 9091, 8200, 2049]` and update description
- [x] T2.2: Update `allowed_udp_ports` default to `[51414]` and update description

## Phase 3: main.tf and templates
- [x] T3.1: Confirm `templates/ruleset.nft.tftpl` already renders `tcp dport { ... } accept` and `udp dport { ... } accept` for configured ports (no change required)
- [x] T3.2: Confirm existing `validate_ruleset`, `apply_ruleset`, and `verify_docker_coexistence` trigger on ruleset hash changes (no main.tf change required)

## Phase 4: outputs.tf
- [x] T4.1: Update `allowed_ports` output description to reflect new defaults (`TCP [51414, 9091, 8200, 2049]`; `UDP [51414]`)

## Phase 5: README.md and artifacts
- [x] T5.1: Update README usage example, inputs table defaults, outputs description, and blocked-traffic/ports behavior notes
- [x] T5.2: Update `.infrakit_context.md` default values and append quick-fix entry to `.infrakit_changelog.md`
- [x] T5.3: Run validation gate (`tofu fmt -check`, `tofu init -backend=false`, `tofu validate`)
