terraform {
  required_version = ">= 1.8"

  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.9.9"
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}

variable "ssh_public_key_file" {
  description = "Path to the operator's SSH public key."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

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

resource "libvirt_volume" "ubuntu" {
  name   = "nl2sql-ubuntu-noble.qcow2"
  pool   = "default"
  target = { format = { type = "qcow2" } }
  create = {
    content = {
      url = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
    }
  }
}

resource "libvirt_volume" "disk" {
  for_each   = local.nodes
  name       = "nl2sql-${each.key}.qcow2"
  pool       = libvirt_volume.ubuntu.pool
  capacity   = 20 * 1024 * 1024 * 1024
  allocation = 0
  target     = { format = { type = "qcow2" } }
  backing_store = {
    path   = libvirt_volume.ubuntu.path
    format = { type = "qcow2" }
  }
}

resource "libvirt_cloudinit_disk" "init" {
  for_each = local.nodes
  name     = "nl2sql-${each.key}-cloudinit"
  meta_data = yamlencode({
    instance-id    = "nl2sql-${each.key}"
    local-hostname = "${each.key}-node"
  })
  user_data = "#cloud-config\n${yamlencode({
    hostname            = "${each.key}-node"
    ssh_pwauth          = false
    disable_root        = true
    ssh_authorized_keys = [trimspace(file(pathexpand(var.ssh_public_key_file)))]
    package_update      = true
    packages            = ["puppet-agent", "ufw", "chrony"]
    runcmd = concat(
      [
        "ufw default deny incoming",
        "ufw default allow outgoing",
        "ufw allow from ${local.gateway} to any port 22 proto tcp",
      ],
      each.key == "app" ? [
        "ufw allow from ${local.subnet} to any port 80 proto tcp",
        "ufw allow from ${local.nodes.ops.ip} to any port 5666 proto tcp",
      ] : [],
      ["ufw --force enable"]
    )
  })}"
  network_config = yamlencode({
    version = 2
    ethernets = {
      lab = {
        match       = { driver = "virtio_net" }
        dhcp4       = false
        addresses   = ["${each.value.ip}/24"]
        routes      = [{ to = "default", via = local.gateway }]
        nameservers = { addresses = [local.gateway] }
      }
    }
  })
}

resource "libvirt_volume" "init" {
  for_each = local.nodes
  name     = "nl2sql-${each.key}-cloudinit.iso"
  pool     = libvirt_volume.ubuntu.pool
  create   = { content = { url = libvirt_cloudinit_disk.init[each.key].path } }
}

resource "libvirt_domain" "node" {
  for_each  = local.nodes
  name      = "${each.key}-node"
  type      = "kvm"
  memory    = each.value.memory
  vcpu      = 2
  running   = true
  autostart = true

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
  }

  devices = {
    disks = [
      {
        source = { volume = { pool = libvirt_volume.disk[each.key].pool, volume = libvirt_volume.disk[each.key].name } }
        target = { bus = "virtio", dev = "vda" }
        driver = { type = "qcow2" }
      },
      {
        device = "cdrom"
        source = { volume = { pool = libvirt_volume.init[each.key].pool, volume = libvirt_volume.init[each.key].name } }
        target = { bus = "sata", dev = "sda" }
      },
    ]
    interfaces = [{
      type   = "network"
      model  = { type = "virtio" }
      source = { network = { network = libvirt_network.lab.name } }
    }]
    consoles = [{ type = "pty", target = { type = "serial", port = "0" } }]
  }
}

output "hosts" {
  description = "Private IPv4 addresses for the app and monitoring nodes."
  value       = { for role, node in local.nodes : role => node.ip }
}
