output "instances" {
  description = "Lima instance names for the app and monitoring nodes."
  value       = { for role, node in terraform_data.node : role => node.output.name }
}
