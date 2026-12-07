locals {
  networks = [{ lima = "user-v2" }]
  provision = [{
    mode   = "boot"
    script = <<-BASH
      set -eu
      if [ ! -s /etc/resolv.conf ]; then
        gateway=$(ip -4 route show default | awk 'NR == 1 { print $3 }')
        test -n "$gateway"
        rm -f /etc/resolv.conf
        printf 'nameserver %s\n' "$gateway" > /etc/resolv.conf
      fi
    BASH
  }]
}
