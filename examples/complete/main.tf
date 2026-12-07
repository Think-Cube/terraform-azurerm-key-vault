terraform {
  required_version = ">= 1.14"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

provider "azurerm" {
  features {}
}

data "azurerm_client_config" "current" {}

module "resource_group" {
  source = "git::https://github.com/Think-Cube/terraform-azurerm-resource-group.git?ref=v1.0.1"

  name     = "rg-app-prod-weu"
  location = var.location
}

module "log_analytics_workspace" {
  source = "git::https://github.com/Think-Cube/terraform-azurerm-log-analytics-workspace.git?ref=v1.0.0"

  name                = "log-app-prod-weu"
  resource_group_name = module.resource_group.name
  location            = var.location
}

module "app_identity" {
  source = "git::https://github.com/Think-Cube/terraform-azurerm-user-assigned-identity.git?ref=v1.0.0"

  name                = "id-app-prod-weu"
  resource_group_name = module.resource_group.name
  location            = var.location
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-app-prod-weu"
  resource_group_name = module.resource_group.name
  location            = var.location
  address_space       = ["10.20.0.0/16"]
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-private-endpoints"
  resource_group_name  = module.resource_group.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.20.1.0/24"]
}

resource "azurerm_private_dns_zone" "key_vault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = module.resource_group.name
}

resource "azurerm_private_dns_zone_virtual_network_link" "key_vault" {
  name                = "vnet-app-prod-weu"
  private_dns_zone_id = azurerm_private_dns_zone.key_vault.id
  virtual_network_id  = azurerm_virtual_network.this.id
}

# Generated for this run only and written to the vault, never to the state.
ephemeral "random_password" "database" {
  length = 32
}

# A production vault reached only through a private endpoint, with an audit
# log, a key that rotates itself, a TLS certificate that renews itself and an
# application identity that may only read secrets. Terraform must run from a
# network that reaches the private endpoint to manage the secrets, keys and
# certificate.
module "key_vault" {
  # Outside this repository:
  # source = "git::https://github.com/Think-Cube/terraform-azurerm-key-vault.git?ref=v1.0.1"
  source = "../.."

  name                = var.name
  resource_group_name = module.resource_group.name
  location            = var.location
  sku_name            = "premium"

  private_endpoints = {
    primary = {
      subnet_resource_id            = azurerm_subnet.private_endpoints.id
      private_dns_zone_resource_ids = [azurerm_private_dns_zone.key_vault.id]
    }
  }

  role_assignments = {
    deployer = {
      role_definition_id_or_name = "Key Vault Administrator"
      principal_id               = data.azurerm_client_config.current.object_id
    }
    app = {
      role_definition_id_or_name = "Key Vault Secrets User"
      principal_id               = module.app_identity.principal_id
      principal_type             = "ServicePrincipal"
    }
  }

  secrets = {
    database-password = {
      content_type    = "password"
      expiration_date = "2027-12-31T00:00:00Z"
    }
  }
  secret_values = {
    database-password = ephemeral.random_password.database.result
  }

  keys = {
    storage-cmk = {
      key_type = "RSA-HSM"
      key_size = 3072
      key_opts = ["wrapKey", "unwrapKey"]
      rotation_policy = {
        expire_after         = "P1Y"
        notify_before_expiry = "P30D"
        automatic            = { time_before_expiry = "P60D" }
      }
    }
  }

  certificates = {
    app-tls = {
      policy = {
        subject   = "CN=app.example.com"
        dns_names = ["app.example.com"]
      }
    }
  }
  certificate_contacts = [{ email = "platform-team@example.com" }]

  diagnostic_settings = {
    audit = {
      workspace_resource_id = module.log_analytics_workspace.id
      log_groups            = ["audit"]
    }
  }

  lock = {
    kind  = "CanNotDelete"
    notes = "Production secrets."
  }

  tags = {
    environment = "production"
  }
}
