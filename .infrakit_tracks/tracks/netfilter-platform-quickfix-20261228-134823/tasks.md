# Quick-Fix Tasks: netfilter-platform

**Track**: `netfilter-platform-quickfix-20261228-134823`
**Generated**: 2026-12-28
**Source Plan**: `.infrakit_tracks/tracks/netfilter-platform-quickfix-20261228-134823/plan.md`

## Phase 1: versions.tf
- [ ] T1.1: Confirm `versions.tf` constraints remain unchanged (`>= 1.6, < 2.0`; `hashicorp/local ~> 2.9`)

## Phase 2: variables.tf
- [ ] T2.1: Add `nfs_interface` variable (`string`, default `"enp4s0"`, Linux interface validation)
- [ ] T2.2: Add `nfs_allowed_clients` variable (`list(string)`, default `["192.168.0.0/24"]`, IPv4 CIDR validation)

## Phase 3: main.tf
- [ ] T3.1: Add `local.nfs_tcp_ports = [111, 2049, 20048, 32765, 32768]` and `local.nfs_udp_ports = [111, 2049, 20048, 32765, 32768]`
- [ ] T3.2: Pass `nfs_interface`, `nfs_allowed_clients`, `nfs_tcp_ports`, `nfs_udp_ports` into `templatefile` for `ruleset.nft.tftpl`
- [ ] T3.3: Confirm ruleset hash change triggers existing `validate_ruleset`, `apply_ruleset`, `verify_docker_coexistence` (no trigger logic changes required)

## Phase 4: templates/ruleset.nft.tftpl
- [ ] T4.1: Render LAN-scoped TCP and UDP accepts for NFS/RPC ports from each `nfs_allowed_clients` CIDR on `nfs_interface`, before `extra_rules` and final drop

## Phase 5: outputs.tf
- [ ] T5.1: Add `nfs_ports` output describing fixed NFS TCP/UDP ports

## Phase 6: README.md and artifacts
- [ ] T6.1: Update README inputs table, outputs table, usage example if needed, and document NFS LAN rules + host RPC port pinning prerequisite/ports
- [ ] T6.2: Update `.infrakit_context.md` interface summary and defaults
- [ ] T6.3: Append quick-fix entry to `.infrakit_changelog.md`

## Phase 7: Host NFS RPC port pinning (prerequisite for deterministic firewall rules)
- [ ] T7.1: Write `/etc/nfs.conf.d/10-infrakit-nfs-ports.conf` with fixed nfsd/mountd/statd/lockd ports
- [ ] T7.2: Restart NFS services and verify `rpcinfo -p` shows 111, 2049, 20048, 32765, 32768 as the served ports

## Phase 8: Validation gate
- [ ] T8.1: Run `tofu fmt -check`, `tofu init -backend=false`, `tofu validate` in `modules/netfilter-platform` and fix any failures
