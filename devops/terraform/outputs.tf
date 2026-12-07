output "hosts" {
  description = "Private IPv4 addresses for the app and monitoring nodes."
  value       = { for role, node in local.nodes : role => node.ip }
}
