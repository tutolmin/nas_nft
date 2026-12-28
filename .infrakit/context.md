# Project Context

## Project Information

| Property | Value |
|----------|-------|
| **Project Name** | Local NFT firewall |
| **Cloud Provider** | None (local host) |
| **Base API Group** | N/A (Terraform project) |
| **Environments** | prod |
| **Last Updated** | 2026-12-28 |

---

## Naming Conventions

| Resource Type | Convention | Example |
|---------------|------------|---------|
| XRD Kind | N/A (Terraform project) | — |
| Claim Kind | N/A (Terraform project) | — |
| Composition Name | N/A (Terraform project) | — |
| Cloud Resource | kebab-case simple | `nftables-input-chain`, `wireguard-peer` |
| Track Name | kebab-case with timestamp | `nftables-firewall-20261228-120000` |

---

## Cloud Provider Defaults

**Provider**: None (local host)

| Setting | Default Value |
|---------|---------------|
| Default Region | N/A |
| Provider Package | N/A |
| Provider Config Name | `default` |

---

## Security Standards

- Default firewall chains policy: `DROP`
- No ports should be opened unless specifically configured

---

## Network Architecture

**Topology**: Single host, local network and WireGuard peers

**Account Structure**: N/A (single local host)

**VPC Strategy**: N/A (no cloud networking)

**Connectivity**: Local network interface plus WireGuard peer tunnels

---

## DR & HA

| Requirement | Production | Staging | Dev |
|-------------|------------|---------|-----|
| RTO | None | N/A | N/A |
| RPO | None | N/A | N/A |
| HA | None | N/A | N/A |

**Availability SLOs**: None specified

---

## Architecture Decisions

- None specified (TODO)

---

## Organization Standards

- All resources must follow the naming conventions above
- All managed resources must include required tags (see `.infrakit/tagging-standard.md`)
- All production resources must meet security requirements above
- Connection secrets must be published for all resources that have endpoints
