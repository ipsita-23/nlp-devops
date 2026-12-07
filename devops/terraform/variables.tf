variable "ssh_public_key_file" {
  description = "Path to the operator's SSH public key."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}
