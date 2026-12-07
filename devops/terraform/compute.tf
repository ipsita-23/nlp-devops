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
  user_data = "#cloud-config\n${yamlencode(merge({
    hostname       = "${each.key}-node"
    package_update = true
    packages       = ["puppet-agent", "ufw", "chrony"]
  }, local.guest_security[each.key]))}"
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
