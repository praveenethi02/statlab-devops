terraform {
  required_version = ">= 1.6, < 2.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# The subscription comes from ARM_SUBSCRIPTION_ID and the login from `az login`.
provider "azurerm" {
  features {}

  # Skip auto-registering every Azure service (it can hang for minutes on a new
  # student subscription). Register what this stack needs once, by hand:
  #   az provider register --namespace Microsoft.Network --wait
  #   az provider register --namespace Microsoft.Compute --wait
  resource_provider_registrations = "none"
}

# ---------------------------------------------------------------- secrets ---
# Generated once and kept in terraform.tfstate (never commit the state file).
resource "random_password" "app_secret" {
  length  = 48
  special = false
}

resource "random_password" "postgres" {
  length  = 32
  special = false
}

resource "random_string" "dns" {
  length  = 6
  upper   = false
  special = false
}

# ---------------------------------------------------------------- network ---
resource "azurerm_resource_group" "app" {
  name     = "${var.prefix}-rg"
  location = var.location
  tags     = local.tags
}

resource "azurerm_virtual_network" "app" {
  name                = "${var.prefix}-vnet"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  address_space       = ["10.60.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "app" {
  name                 = "app"
  resource_group_name  = azurerm_resource_group.app.name
  virtual_network_name = azurerm_virtual_network.app.name
  address_prefixes     = ["10.60.1.0/24"]
}

resource "azurerm_public_ip" "app" {
  name                = "${var.prefix}-ip"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "${var.prefix}-${random_string.dns.result}"
  tags                = local.tags
}

# Firewall: HTTP open to everyone, SSH only from one address (or not at all).
resource "azurerm_network_security_group" "app" {
  name                = "${var.prefix}-nsg"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  tags                = local.tags

  security_rule {
    name                       = "allow-http"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  dynamic "security_rule" {
    for_each = var.ssh_allowed_cidr == "" ? [] : [var.ssh_allowed_cidr]
    content {
      name                       = "allow-ssh"
      priority                   = 110
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "22"
      source_address_prefix      = security_rule.value
      destination_address_prefix = "*"
    }
  }
}

resource "azurerm_network_interface" "app" {
  name                = "${var.prefix}-nic"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  tags                = local.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.app.id
  }
}

resource "azurerm_network_interface_security_group_association" "app" {
  network_interface_id      = azurerm_network_interface.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

# --------------------------------------------------------------------- VM ---
locals {
  tags = {
    project    = "statlab"
    managed_by = "terraform"
  }

  allowed_hosts = join(",", [
    azurerm_public_ip.app.ip_address,
    azurerm_public_ip.app.fqdn,
    "localhost",
    "127.0.0.1",
  ])

  cloud_init = templatefile("${path.module}/cloud-init.yaml.tftpl", {
    compose           = file("${path.module}/compose.azure.yaml")
    backend_image     = "${var.dockerhub_user}/statlab-backend:${var.image_tag}"
    frontend_image    = "${var.dockerhub_user}/statlab-frontend:${var.image_tag}"
    app_secret        = random_password.app_secret.result
    postgres_password = random_password.postgres.result
    allowed_hosts     = local.allowed_hosts
  })
}

resource "azurerm_linux_virtual_machine" "app" {
  name                  = "${var.prefix}-vm"
  resource_group_name   = azurerm_resource_group.app.name
  location              = azurerm_resource_group.app.location
  size                  = var.vm_size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.app.id]
  custom_data           = base64encode(local.cloud_init)
  tags                  = local.tags

  # Key-only login; password authentication stays disabled.
  admin_ssh_key {
    username   = var.admin_username
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # The startup script runs only on first boot; changing it would rebuild the
  # VM and wipe the database, so ignore later edits.
  lifecycle {
    ignore_changes = [custom_data]
  }
}
