output "app_url" {
  description = "Open this in a browser about 5 minutes after apply."
  value       = "http://${azurerm_public_ip.app.fqdn}"
}

output "public_ip" {
  value = azurerm_public_ip.app.ip_address
}

output "health_url" {
  value = "http://${azurerm_public_ip.app.ip_address}/api/health"
}

output "ssh_command" {
  value = var.ssh_allowed_cidr == "" ? "SSH is closed (set ssh_allowed_cidr to open it)" : "ssh ${var.admin_username}@${azurerm_public_ip.app.ip_address}"
}
