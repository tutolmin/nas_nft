locals {
  module_name = "netfilter-platform"
  environment = "prod"
  track_name  = "netfilter-platform-20261228-123834"

  family      = "inet"
  table_ident = "infrakit_filter"
  table_name  = "${local.family} ${local.table_ident}"
  chain_name  = "infrakit_input"

  managed_chains = [local.chain_name]

  ruleset_path             = "/etc/nftables.d/infrakit-filter.nft"
  ruleset_candidate_path   = "/etc/nftables.d/infrakit-filter.nft.new"
  ruleset_backup_path      = "/etc/nftables.d/infrakit-filter.nft.bak"
  plugin_path              = "/usr/share/netfilter-persistent/plugins.d/80-infrakit-filter"
  verification_marker_path = "/etc/nftables.d/infrakit-filter.docker-coexistence"
  pre_snapshot_path        = "/etc/nftables.d/infrakit-filter.docker-pre.sha256"

  effective_trusted_interfaces = sort(distinct(concat(var.trusted_interfaces, [var.wireguard_interface, "lo"])))
  trusted_interface_set        = join(", ", formatlist("\"%s\"", local.effective_trusted_interfaces))

  ruleset_content = templatefile("${path.module}/templates/ruleset.nft.tftpl", {
    track_name            = local.track_name
    environment           = local.environment
    module_name           = local.module_name
    family                = local.family
    table_ident           = local.table_ident
    chain_name            = local.chain_name
    base_policy           = var.base_policy
    trusted_interfaces    = local.effective_trusted_interfaces
    trusted_interface_set = local.trusted_interface_set
    allow_icmp            = var.allow_icmp
    allowed_tcp_ports     = var.allowed_tcp_ports
    allowed_udp_ports     = var.allowed_udp_ports
    extra_rules           = var.extra_nft_rules
  })

  persistence_plugin_content = templatefile("${path.module}/templates/netfilter-persistent-plugin.sh.tftpl", {
    track_name   = local.track_name
    ruleset_path = local.ruleset_path
    family       = local.family
    table_ident  = local.table_ident
  })
}

resource "local_file" "ruleset_candidate" {
  filename             = local.ruleset_candidate_path
  content              = local.ruleset_content
  file_permission      = "0644"
  directory_permission = "0755"
}

resource "local_file" "persistence_plugin" {
  count = var.enable_persistence ? 1 : 0

  filename             = local.plugin_path
  content              = local.persistence_plugin_content
  file_permission      = "0755"
  directory_permission = "0755"
}

resource "terraform_data" "validate_ruleset" {
  triggers_replace = {
    ruleset_sha256 = sha256(local.ruleset_content)
    candidate_path = local.ruleset_candidate_path
  }

  depends_on = [local_file.ruleset_candidate]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      install -d -m 0755 /etc/nftables.d
      nft -c -f '${local.ruleset_candidate_path}'
    EOT
  }
}

resource "terraform_data" "apply_ruleset" {
  triggers_replace = {
    ruleset_sha256    = sha256(local.ruleset_content)
    persistence       = tostring(var.enable_persistence)
    plugin_sha256     = sha256(local.persistence_plugin_content)
    ruleset_path      = local.ruleset_path
    candidate_path    = local.ruleset_candidate_path
    backup_path       = local.ruleset_backup_path
    plugin_path       = local.plugin_path
    table_family      = local.family
    table_ident       = local.table_ident
    marker_path       = local.verification_marker_path
    pre_snapshot_path = local.pre_snapshot_path
  }

  depends_on = [
    terraform_data.validate_ruleset,
    local_file.persistence_plugin,
  ]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      CANDIDATE='${local.ruleset_candidate_path}'
      FINAL='${local.ruleset_path}'
      BACKUP='${local.ruleset_backup_path}'
      PLUGIN='${local.plugin_path}'
      PRE='${local.pre_snapshot_path}'
      FAMILY='${local.family}'
      TABLE='${local.table_ident}'
      ENABLE_PERSISTENCE='${var.enable_persistence}'

      install -d -m 0755 /etc/nftables.d
      install -d -m 0755 "$(dirname "$PRE")"

      snapshot_non_module() {
        nft list tables | awk '{print $2 " " $3}' | sort | while read -r FAM NAME; do
          if [ "$FAM" = "$FAMILY" ] && [ "$NAME" = "$TABLE" ]; then
            continue
          fi
          printf 'table %s %s\n' "$FAM" "$NAME"
          nft list table "$FAM" "$NAME" | awk '/^[[:space:]]*chain / {print "  chain " $2}' | sort
        done | sha256sum | awk '{print $1}'
      }

      snapshot_non_module > "$PRE"

      if [ -f "$FINAL" ]; then
        cp -p "$FINAL" "$BACKUP"
      fi

      nft -c -f "$CANDIDATE"

      install -m 0644 "$CANDIDATE" "$FINAL.tmp"
      mv "$FINAL.tmp" "$FINAL"

      if ! nft -f "$FINAL"; then
        echo "infrakit netfilter platform: failed to load module-owned ruleset; restoring previous module ruleset" >&2
        if [ -f "$BACKUP" ]; then
          cp -p "$BACKUP" "$FINAL"
          nft -f "$FINAL" || true
        else
          rm -f "$FINAL"
          nft delete table "$FAMILY" "$TABLE" >/dev/null 2>&1 || true
        fi
        exit 1
      fi

      if [ "$ENABLE_PERSISTENCE" = "true" ] && [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
        systemctl enable netfilter-persistent.service >/dev/null
      fi

      if [ "$ENABLE_PERSISTENCE" != "true" ]; then
        rm -f "$PLUGIN"
      fi
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/bin/bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      FAMILY='${self.triggers_replace["table_family"]}'
      TABLE='${self.triggers_replace["table_ident"]}'
      FINAL='${self.triggers_replace["ruleset_path"]}'
      BACKUP='${self.triggers_replace["backup_path"]}'
      PLUGIN='${self.triggers_replace["plugin_path"]}'
      MARKER='${self.triggers_replace["marker_path"]}'
      PRE='${self.triggers_replace["pre_snapshot_path"]}'

      if nft list table "$FAMILY" "$TABLE" >/dev/null 2>&1; then
        nft delete table "$FAMILY" "$TABLE"
      fi
      rm -f "$FINAL" "$BACKUP" "$PLUGIN" "$MARKER" "$PRE"
    EOT
  }
}

resource "terraform_data" "verify_docker_coexistence" {
  input = "verified"

  triggers_replace = {
    ruleset_sha256 = sha256(local.ruleset_content)
    persistence    = tostring(var.enable_persistence)
  }

  depends_on = [terraform_data.apply_ruleset]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      PRE='${local.pre_snapshot_path}'
      MARKER='${local.verification_marker_path}'
      FAMILY='${local.family}'
      TABLE='${local.table_ident}'

      if ! nft list table "$FAMILY" "$TABLE" >/dev/null 2>&1; then
        echo "infrakit netfilter platform: module-owned table $FAMILY $TABLE is missing after apply" >&2
        exit 1
      fi

      if [ ! -f "$PRE" ]; then
        echo "infrakit netfilter platform: pre-apply non-module ruleset snapshot is missing" >&2
        exit 1
      fi

      current_snapshot() {
        nft list tables | awk '{print $2 " " $3}' | sort | while read -r FAM NAME; do
          if [ "$FAM" = "$FAMILY" ] && [ "$NAME" = "$TABLE" ]; then
            continue
          fi
          printf 'table %s %s\n' "$FAM" "$NAME"
          nft list table "$FAM" "$NAME" | awk '/^[[:space:]]*chain / {print "  chain " $2}' | sort
        done | sha256sum | awk '{print $1}'
      }

      BEFORE=$(cat "$PRE")
      AFTER=$(current_snapshot)

      if [ "$BEFORE" != "$AFTER" ]; then
        echo "infrakit netfilter platform: Docker or other non-module nftables tables changed during apply" >&2
        exit 1
      fi

      printf '1\n' > "$MARKER"
    EOT
  }
}
