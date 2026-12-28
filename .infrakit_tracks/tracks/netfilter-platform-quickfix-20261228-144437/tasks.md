# Quick-Fix Tasks: netfilter-platform

**Track**: `netfilter-platform-quickfix-20261228-144437`
**Generated**: 2026-12-28
**Source Plan**: `.infrakit_tracks/tracks/netfilter-platform-quickfix-20261228-144437/plan.md`

## Phase 1: versions.tf
- [x] T1.1: Confirm `versions.tf` constraints remain unchanged (`>= 1.6, < 2.0`; `hashicorp/local ~> 2.9`)

## Phase 2: specification
- [x] T2.1: Update `.infrakit_tracks/tracks/netfilter-platform-20261228-123834/spec.md` defaults for `allowed_tcp_ports` and `allowed_udp_ports` to current lists and add per-port purpose rationale in How It Should Work and Inputs tables
- [x] T2.2: Update spec security/acceptance statements that still claim no ports are opened by default, keeping the "only explicitly configured ports" rule

## Phase 3: variables.tf
- [x] T3.1: Update `allowed_tcp_ports` description with purposes: Transmission peer 51414, Transmission web UI 9091, MiniDLNA HTTP 8200, NFS server 2049
- [x] T3.2: Update `allowed_udp_ports` description with purposes: Transmission peer 51414, MiniDLNA SSDP/UPnP discovery 1900

## Phase 4: main.tf / templates / outputs.tf
- [x] T4.1: Confirm `main.tf`, `templates/ruleset.nft.tftpl`, and `outputs.tf` require no functional changes

## Phase 5: README.md and artifacts
- [x] T5.1: Update README inputs table and add/document default port rationale matching the specification
- [x] T5.2: Update `.infrakit_context.md` port descriptions/rationale and append quick-fix entry to `.infrakit_changelog.md`
- [x] T5.3: Run validation gate (`tofu fmt -check`, `tofu init -backend=false`, `tofu validate`)
