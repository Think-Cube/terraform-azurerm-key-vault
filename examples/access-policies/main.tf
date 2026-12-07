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

  name     = "rg-legacy-weu"
  location = var.location
}

# A vault with the access policy model, for environments that cannot use Azure
# RBAC yet, such as teams without permission to create role assignments.
module "key_vault" {
  # Outside this repository:
  # source = "git::https://github.com/Think-Cube/terraform-azurerm-key-vault.git?ref=v1.0.0"
  source = "../.."

  name                = var.name
  resource_group_name = module.resource_group.name
  location            = var.location

  rbac_authorization_enabled = false

  public_network_access_enabled = true
  network_acls = {
    ip_rules = var.allowed_ip_ranges
  }

  access_policies = {
    deployer = {
      object_id               = data.azurerm_client_config.current.object_id
      secret_permissions      = ["Get", "List", "Set", "Delete", "Recover", "Backup", "Restore"]
      key_permissions         = ["Get", "List", "Create", "Delete", "Recover", "Backup", "Restore", "GetRotationPolicy", "SetRotationPolicy"]
      certificate_permissions = ["Get", "List", "Create", "Delete", "Recover", "Backup", "Restore", "ManageContacts"]
    }
    app_readers = {
      object_id          = var.app_readers_group_object_id
      secret_permissions = ["Get", "List"]
    }
  }

  # Access policies cover data access only; management access still uses RBAC.
  role_assignments = {
    app_readers = {
      role_definition_id_or_name = "Reader"
      principal_id               = var.app_readers_group_object_id
      principal_type             = "Group"
    }
  }
}
