locals {
  guest_security = {
    for role in keys(local.nodes) : role => {
      ssh_pwauth          = false
      disable_root        = true
      ssh_authorized_keys = [trimspace(file(pathexpand(var.ssh_public_key_file)))]
      runcmd = concat(
        [
          "ufw default deny incoming",
          "ufw default allow outgoing",
          "ufw allow from ${local.gateway} to any port 22 proto tcp",
        ],
        role == "app" ? [
          "ufw allow from ${local.subnet} to any port 80 proto tcp",
          "ufw allow from ${local.nodes.ops.ip} to any port 5666 proto tcp",
        ] : [],
        ["ufw --force enable"]
      )
    }
  }
}
