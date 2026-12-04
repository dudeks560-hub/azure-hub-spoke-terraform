output "ssh_commands" {
  description = "Ready-to-use SSH login commands for your terminal"
  value = {
    nva    = "ssh -i ssh_key.pem ${var.admin_username}@${azurerm_public_ip.nva.ip_address}"
    spoke1 = "ssh -i ssh_key.pem ${var.admin_username}@${azurerm_public_ip.spoke1.ip_address}"
    spoke2 = "ssh -i ssh_key.pem ${var.admin_username}@${azurerm_public_ip.spoke2.ip_address}"
  }
}

output "private_ips" {
  description = "Private IP addresses of the VMs for ping tests"
  value = {
    nva    = azurerm_network_interface.nva.private_ip_address
    spoke1 = azurerm_network_interface.spoke1.private_ip_address
    spoke2 = azurerm_network_interface.spoke2.private_ip_address
  }
}