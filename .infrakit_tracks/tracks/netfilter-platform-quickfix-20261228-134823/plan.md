# Quick-Fix Plan: netfilter-platform

## Requirement
Allow local-net clients to connect to the host's NFS server (rpcbind, NFS, mountd, statd, lockd) while keeping the module-owned input chain default `DROP` and leaving all non-module rulesets unchanged.

## Assumptions
- NFS clients are on the IPv4 LAN `192.168.0.0/24` arriving on `enp4s0`, matching the existing `/etc/exports` scope.
- Both NFSv3 and NFSv4 should work. NFSv3 helper RPC services currently use random ephemeral ports, so host-side NFS RPC ports are pinned to fixed values via a host drop-in (outside this firewall module):
  - `/etc/nfs.conf.d/10-infrakit-nfs-ports.conf`
  - `nfsd` 2049/tcp+udp, `mountd` 20048/tcp+udp, `statd` 32765/tcp+udp, `lockd` 32768/tcp+udp; `rpcbind` stays 111/tcp+udp.
- Firewall rules for NFS are scoped to `iifname "enp4s0" ip saddr 192.168.0.0/24` instead of opening NFS/RPC ports globally.
- Existing global `allowed_tcp_ports` / `allowed_udp_ports` defaults remain unchanged (including TCP 2049 already configured).
- NFS RPC helper port pinning is a host prerequisite because the netfilter module owns only firewall artifacts, not NFS daemon configuration. It will be applied and verified during implementation/apply and documented in the module README.

## Infrastructure Context

| Property | Value |
|----------|-------|
| **Track** | `netfilter-platform-quickfix-20261228-134823` |
| **Cloud Provider** | None (local host — Debian Linux) |
| **Module Directory** | `./modules/netfilter-platform` |
| **New or Update** | Amend existing |

## Input Variables Design

Two new variables:

| Variable | Type | Required | Default | Description | Validation |
|----------|------|----------|---------|-------------|------------|
| `nfs_interface` | `string` | no | `"enp4s0"` | Linux interface on which NFS/RPC clients are accepted. | Valid Linux interface name `^[A-Za-z0-9_.-]{1,15}$` |
| `nfs_allowed_clients` | `list(string)` | no | `["192.168.0.0/24"]` | IPv4 CIDR ranges allowed to reach the NFS/RPC ports on `nfs_interface`. Empty list disables the NFS rules. | Each entry is a valid IPv4 CIDR via `can(cidrnetmask(cidr))` |

Existing `allowed_tcp_ports` and `allowed_udp_ports` defaults are unchanged.

## Resources to Provision

No new provider resources or providers are introduced. Existing resources are previously verified against the registry (`local_file` from `hashicorp/local ~> 2.9`: `filename`, `content`, `file_permission`, `directory_permission`; `terraform_data`: `input`, `triggers_replace`, `output`, provisioners):

| # | Resource Type | Name | Key Arguments (verified) | Purpose |
|---|---------------|------|--------------------------|---------|
| 1 | `local_file` | `ruleset_candidate` (existing) | `content` from updated template | Render LAN-scoped NFS accepts in module ruleset; hash change triggers revalidation/reapply |
| 2 | `terraform_data` | `validate_ruleset` (existing) | `triggers_replace.ruleset_sha256` | Validate updated ruleset with `nft -c -f` |
| 3 | `terraform_data` | `apply_ruleset` (existing) | `triggers_replace.ruleset_sha256` | Backup, install, atomically apply module-owned table with rollback |
| 4 | `terraform_data` | `verify_docker_coexistence` (existing) | `triggers_replace.ruleset_sha256` | Confirm non-module tables/chains unchanged after apply |

Host prerequisite (not Terraform-managed): `/etc/nfs.conf.d/10-infrakit-nfs-ports.conf` pinning NFS RPC ports, then `systemctl restart nfs-server nfs-mountd rpc-statd` (or `nfs-utils`) and verify with `rpcinfo -p`.

Template rule shape added to `infrakit_input` (for each CIDR in `nfs_allowed_clients`):

```nft
iifname "enp4s0" ip saddr 192.168.0.0/24 tcp dport { 111, 2049, 20048, 32765, 32768 } accept
iifname "enp4s0" ip saddr 192.168.0.0/24 udp dport { 111, 2049, 20048, 32765, 32768 } accept
```

## Output Values Design

| Output | Source | Description |
|--------|--------|-------------|
| `nfs_ports` (new) | `{ tcp = local.nfs_tcp_ports, udp = local.nfs_udp_ports }` | Fixed TCP/UDP ports allowed from `nfs_allowed_clients` to the NFS server |
| `allowed_ports` (existing) | `{ tcp = var.allowed_tcp_ports, udp = var.allowed_udp_ports }` | Existing globally opened ports, unchanged |

## Tagging & Security

- Required cloud tags are N/A for local nftables artifacts; ruleset headers retain `managed-by=terraform`, `environment=prod`, and module metadata.
- NFS/RPC ports are restricted to the LAN interface and LAN CIDR; they are not opened to all incoming interfaces/internet.
- Default input chain policy remains `drop` with log-and-drop catch-all; non-module tables (Docker, `torrent_opt`, etc.) are never modified.
- No secrets or credentials introduced; pessimistic provider pin (`~> 2.9`) unchanged.
- Host NFS port drop-in uses fixed, non-privileged high ports for RPC helpers and restarts only NFS services; existing exports remain unchanged.
