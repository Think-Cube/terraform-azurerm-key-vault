terraform {
  required_version = ">= 1.14"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

provider "azurerm" {
  features {}
}

data "azurerm_client_config" "current" {}

module "resource_group" {
  source = "git::https://github.com/Think-Cube/terraform-azurerm-resource-group.git?ref=v1.0.1"

  name     = "rg-app-dev-weu"
  location = var.location
}

# A small project without a private network: the public endpoint is on, but
# only the listed addresses get through, and the deployer manages the secrets.
module "key_vault" {
  # Outside this repository:
  # source = "git::https://github.com/Think-Cube/terraform-azurerm-key-vault.git?ref=v1.0.1"
  source = "../.."

  name                = var.name
  resource_group_name = module.resource_group.name
  location            = var.location

  public_network_access_enabled = true
  network_acls = {
    ip_rules = var.allowed_ip_ranges
  }

  role_assignments = {
    deployer = {
      role_definition_id_or_name = "Key Vault Secrets Officer"
      principal_id               = data.azurerm_client_config.current.object_id
    }
  }
}
