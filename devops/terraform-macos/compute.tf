locals {
  memory = {
    app = "2GiB"
    ops = "1GiB"
  }
}

resource "terraform_data" "node" {
  for_each = local.memory

  input = {
    name = "nl2sql-${each.key}-node"
    home = pathexpand("~/.lima")
  }

  triggers_replace = yamlencode({
    vmType = "vz"
    arch   = "aarch64"
    cpus   = 2
    memory = each.value
    disk   = "20GiB"
    images = [{
      arch     = "aarch64"
      location = var.ubuntu_image
    }]
    mounts       = []
    containerd   = { system = false, user = false }
    networks     = local.networks
    portForwards = local.port_forwards[each.key]
    provision    = local.provision
  })

  # shortcut: Terraform tracks the Lima configuration, while verify checks that the VMs are live.
  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-e", "-c"]
    environment = {
      LIMA_HOME          = self.input.home
      NL2SQL_LIMA_NAME   = self.input.name
      NL2SQL_LIMA_CONFIG = self.triggers_replace
    }
    command = <<-BASH
      config=$(mktemp -t nl2sql-lima)
      trap 'rm -f "$config"' EXIT
      printf '%s\n' "$NL2SQL_LIMA_CONFIG" > "$config"
      mkdir -p "$LIMA_HOME"
      # The first Lima create generates a shared SSH key.
      lockf -k "$LIMA_HOME/.nl2sql-create.lock" limactl create --tty=false --name "$NL2SQL_LIMA_NAME" "$config"
      status=0
      limactl start --tty=false --timeout=15m "$NL2SQL_LIMA_NAME" &&
        limactl shell "$NL2SQL_LIMA_NAME" -- cloud-init status --wait --long || status=$?
      if [[ $status != 0 && $status != 2 ]]; then
        limactl delete --force "$NL2SQL_LIMA_NAME"
        exit 1
      fi
    BASH
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/bin/bash", "-e", "-c"]
    environment = {
      LIMA_HOME        = self.input.home
      NL2SQL_LIMA_NAME = self.input.name
    }
    command = <<-BASH
      instances=$(limactl list --quiet)
      if grep -Fxq "$NL2SQL_LIMA_NAME" <<< "$instances"; then
        limactl delete --force "$NL2SQL_LIMA_NAME"
      fi
    BASH
  }
}
