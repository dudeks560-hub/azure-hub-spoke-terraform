resource "azurerm_virtual_network" "hub" {
  name                = "hub-vnet"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = ["10.0.0.0/16"]
}

resource "azurerm_subnet" "hub_nva" {
  name                 = "nva-subnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_network_security_group" "hub" {
  name                = "hub-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  security_rule {
    name                       = "Allow-SSH-From-MyIP"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = local.my_ip_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                         = "Allow-Spokes-Traffic"
    priority                     = 110
    direction                    = "Inbound"
    access                       = "Allow"
    protocol                     = "Icmp"
    source_port_range            = "*"
    destination_port_range       = "*"
    source_address_prefixes      = ["10.1.1.0/24", "10.2.1.0/24"]
    destination_address_prefixes = ["10.1.1.0/24", "10.2.1.0/24"]
  }

  security_rule {
    name                         = "Deny-Other-Spokes-Traffic"
    priority                     = 200
    direction                    = "Inbound"
    access                       = "Deny"
    protocol                     = "*"
    source_port_range            = "*"
    destination_port_range       = "*"
    source_address_prefixes      = ["10.1.1.0/24", "10.2.1.0/24"]
    destination_address_prefixes = ["10.1.1.0/24", "10.2.1.0/24"]
  }
}

resource "azurerm_subnet_network_security_group_association" "hub_nva" {
  subnet_id                 = azurerm_subnet.hub_nva.id
  network_security_group_id = azurerm_network_security_group.hub.id
}

resource "azurerm_public_ip" "nva" {
  name                = "nva-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_network_interface" "nva" {
  name                  = "nva-nic"
  location              = azurerm_resource_group.main.location
  resource_group_name   = azurerm_resource_group.main.name
  ip_forwarding_enabled = true

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.hub_nva.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.0.1.4"
    public_ip_address_id          = azurerm_public_ip.nva.id
  }
}

resource "azurerm_linux_virtual_machine" "nva" {
  name                = "nva-vm"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  size                = var.vm_size
  admin_username      = var.admin_username
  network_interface_ids = [
    azurerm_network_interface.nva.id,
  ]

  admin_ssh_key {
    username   = var.admin_username
    public_key = tls_private_key.ssh.public_key_openssh
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  # Enable packet forwarding (IP forwarding) in the Linux kernel
  custom_data = base64encode(<<-EOF
    #cloud-config
    runcmd:
      - sysctl -w net.ipv4.ip_forward=1
      - echo "net.ipv4.ip_forward=1" >> /etc/sysctl.conf
      - iptables -P FORWARD ACCEPT
  EOF
  )
}