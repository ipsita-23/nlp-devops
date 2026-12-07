locals {
  port_forwards = {
    for role in keys(local.memory) : role => concat(role == "app" ? [{
      guestPort = 80
      hostPort  = 8080
      hostIP    = "127.0.0.1"
      }] : [], [{
      guestIP           = "0.0.0.0"
      guestIPMustBeZero = false
      proto             = "any"
      ignore            = true
    }])
  }
}
