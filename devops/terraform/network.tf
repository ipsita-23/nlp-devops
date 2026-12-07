locals {
  subnet  = "192.168.56.0/24"
  gateway = "192.168.56.1"
  nodes = {
    app = { ip = "192.168.56.10", memory = 4194304 }
    ops = { ip = "192.168.56.20", memory = 2097152 }
  }
}

resource "libvirt_network" "lab" {
  name      = "nl2sql-lab"
  autostart = true
  forward   = { mode = "nat" }
  ips       = [{ address = local.gateway, prefix = 24 }]
}
