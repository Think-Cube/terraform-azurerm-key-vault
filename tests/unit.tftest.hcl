mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-00000000000a"
      object_id = "00000000-0000-0000-0000-00000000000b"
    }
  }
}

variables {
  name                = "kv-test-weu"
  resource_group_name = "rg-test-weu"
  location            = "westeurope"
}

run "defaults" {
  command = plan

  assert {
    condition     = azurerm_key_vault.this.rbac_authorization_enabled && azurerm_key_vault.this.purge_protection_enabled && azurerm_key_vault.this.soft_delete_retention_days == 90
    error_message = "The vault must default to RBAC, purge protection and 90 days of soft delete."
  }

  assert {
    condition     = !azurerm_key_vault.this.public_network_access_enabled && azurerm_key_vault.this.network_acls[0].default_action == "Deny" && azurerm_key_vault.this.network_acls[0].bypass == "AzureServices"
    error_message = "The vault must deny public access by default."
  }

  assert {
    condition     = azurerm_key_vault.this.tenant_id == "00000000-0000-0000-0000-00000000000a" && azurerm_key_vault.this.sku_name == "standard"
    error_message = "The vault must use the provider's tenant and the standard SKU by default."
  }

  assert {
    condition = (
      length(azurerm_key_vault_access_policy.this) + length(azurerm_role_assignment.this) + length(azurerm_key_vault_secret.this) +
      length(azurerm_key_vault_key.this) + length(azurerm_key_vault_certificate.this) + length(azurerm_key_vault_certificate_contacts.this) +
      length(azurerm_private_endpoint.this) + length(azurerm_monitor_diagnostic_setting.this) + length(azurerm_management_lock.this)
    ) == 0
    error_message = "Nothing but the vault may be created by default."
  }
}

run "access_policies" {
  command = plan

  variables {
    rbac_authorization_enabled = false
    access_policies = {
      app = {
        object_id          = "00000000-0000-0000-0000-000000000001"
        secret_permissions = ["Get", "List"]
      }
    }
  }

  assert {
    condition     = !azurerm_key_vault.this.rbac_authorization_enabled
    error_message = "Access policies must turn RBAC off."
  }

  assert {
    condition     = azurerm_key_vault_access_policy.this["app"].tenant_id == "00000000-0000-0000-0000-00000000000a" && azurerm_key_vault_access_policy.this["app"].secret_permissions == tolist(["Get", "List"])
    error_message = "An access policy must default to the vault's tenant and use the given permissions."
  }
}

run "secrets_keys_and_role_assignments" {
  command = plan

  variables {
    sku_name = "premium"
    role_assignments = {
      deployer = {
        role_definition_id_or_name = "Key Vault Administrator"
        principal_id               = "00000000-0000-0000-0000-00000000000b"
      }
    }
    secrets = {
      database-password = {
        content_type    = "password"
        expiration_date = "2027-12-31T00:00:00Z"
      }
    }
    secret_values = {
      database-password = "not-a-real-password"
    }
    keys = {
      cmk = {
        key_type = "RSA-HSM"
        key_size = 3072
        rotation_policy = {
          expire_after         = "P180D"
          notify_before_expiry = "P30D"
          automatic            = { time_before_expiry = "P30D" }
        }
      }
      signing = {
        key_type = "EC"
        curve    = "P-256"
        key_opts = ["sign", "verify"]
      }
    }
  }

  assert {
    condition     = azurerm_key_vault_secret.this["database-password"].name == "database-password" && azurerm_key_vault_secret.this["database-password"].value_wo_version == 1
    error_message = "A secret must be named after its key and written as version 1."
  }

  assert {
    condition     = azurerm_key_vault_key.this["cmk"].rotation_policy[0].automatic[0].time_before_expiry == "P30D" && azurerm_key_vault_key.this["cmk"].key_size == 3072
    error_message = "The key's size and rotation policy must be applied."
  }

  assert {
    condition     = azurerm_key_vault_key.this["signing"].curve == "P-256" && azurerm_key_vault_key.this["signing"].key_opts == tolist(["sign", "verify"])
    error_message = "An EC key must use the given curve and operations."
  }
}

run "certificates" {
  command = plan

  variables {
    certificates = {
      app-tls = {
        policy = {
          subject   = "CN=app.example.com"
          dns_names = ["app.example.com", "www.app.example.com"]
        }
      }
      imported = {}
    }
    certificate_imports = {
      imported = { contents = "bm90LWEtcmVhbC1jZXJ0aWZpY2F0ZQ==", password = "not-a-real-password" }
    }
    certificate_contacts = [{ email = "security@example.com" }]
  }

  assert {
    condition     = azurerm_key_vault_certificate.this["app-tls"].certificate_policy[0].issuer_parameters[0].name == "Self" && azurerm_key_vault_certificate.this["app-tls"].certificate_policy[0].lifetime_action[0].trigger[0].days_before_expiry == 30
    error_message = "A generated certificate must be self-signed and renew 30 days before expiry by default."
  }

  assert {
    condition     = length(azurerm_key_vault_certificate.this["app-tls"].certificate_policy[0].x509_certificate_properties[0].subject_alternative_names[0].dns_names) == 2
    error_message = "The subject alternative names must be applied."
  }

  assert {
    condition     = length(azurerm_key_vault_certificate.this["imported"].certificate) == 1 && length(azurerm_key_vault_certificate.this["imported"].certificate_policy) == 0
    error_message = "A certificate in certificate_imports must be imported."
  }

  assert {
    condition     = length(azurerm_key_vault_certificate_contacts.this) == 1
    error_message = "Certificate contacts must be created."
  }
}

run "private_endpoint_diagnostics_and_lock" {
  command = plan

  variables {
    private_endpoints = {
      primary = {
        subnet_resource_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-net/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pep"
        private_dns_zone_resource_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"]
        ip_configurations             = { static = { private_ip_address = "10.0.1.10" } }
      }
    }
    diagnostic_settings = {
      audit = {
        workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-mon/providers/Microsoft.OperationalInsights/workspaces/log-test"
        log_groups            = ["audit"]
      }
    }
    lock = { kind = "CanNotDelete" }
  }

  assert {
    condition     = azurerm_private_endpoint.this["primary"].name == "pep-kv-test-weu-primary" && azurerm_private_endpoint.this["primary"].private_service_connection[0].subresource_names == tolist(["vault"])
    error_message = "The private endpoint must connect to the vault subresource with a derived name."
  }

  assert {
    condition     = azurerm_private_endpoint.this["primary"].ip_configuration[0].private_ip_address == "10.0.1.10" && azurerm_private_endpoint.this["primary"].private_dns_zone_group[0].name == "default"
    error_message = "The static IP address and DNS zone group must be applied."
  }

  assert {
    condition     = [for log in azurerm_monitor_diagnostic_setting.this["audit"].enabled_log : log.category_group] == ["audit"]
    error_message = "The diagnostic setting must use the given log group."
  }

  assert {
    condition     = azurerm_management_lock.this[0].lock_level == "CanNotDelete"
    error_message = "The lock must be applied."
  }
}

run "issuers_state_secrets_manual_endpoint_and_partner" {
  command = plan

  variables {
    certificate_issuers = {
      digicert = {
        provider_name = "DigiCert"
        account_id    = "1234567"
        org_id        = "7654321"
        admins        = [{ email_address = "pki@example.com", first_name = "PKI" }]
      }
    }
    certificate_issuer_passwords = { digicert = "not-a-real-password" }
    secrets = {
      write-only = {}
      in-state   = {}
    }
    secret_values          = { write-only = "not-a-real-secret" }
    secret_values_in_state = { in-state = "not-a-real-secret" }
    private_endpoints = {
      cross-tenant = {
        subnet_resource_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-net/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pep"
        is_manual_connection = true
        request_message      = "Platform team access"
        edge_zone            = "losangeles"
      }
    }
    diagnostic_settings = {
      partner = { partner_solution_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-mon/providers/Microsoft.Datadog/monitors/dd-test" }
    }
  }

  assert {
    condition     = azurerm_key_vault_certificate_issuer.this["digicert"].name == "digicert" && azurerm_key_vault_certificate_issuer.this["digicert"].admin[0].email_address == "pki@example.com"
    error_message = "A certificate issuer must be named after its key and keep its admins."
  }

  assert {
    condition     = azurerm_key_vault_secret.this["write-only"].value_wo_version == 1 && azurerm_key_vault_secret.this["in-state"].value_wo_version == null
    error_message = "Only secrets outside secret_values_in_state may be write-only."
  }

  assert {
    condition     = azurerm_private_endpoint.this["cross-tenant"].private_service_connection[0].is_manual_connection && azurerm_private_endpoint.this["cross-tenant"].private_service_connection[0].request_message == "Platform team access" && azurerm_private_endpoint.this["cross-tenant"].edge_zone == "losangeles"
    error_message = "The manual connection, request message and edge zone must be applied."
  }

  assert {
    condition     = azurerm_monitor_diagnostic_setting.this["partner"].partner_solution_id != null
    error_message = "A partner solution must be a valid destination."
  }
}

run "rejects_invalid_certificate_issuer" {
  command = plan

  variables {
    certificate_issuers = { letsencrypt = { provider_name = "LetsEncrypt" } }
  }

  expect_failures = [var.certificate_issuers]
}

run "rejects_access_policies_with_rbac" {
  command = plan

  variables {
    access_policies = {
      app = { object_id = "00000000-0000-0000-0000-000000000001", secret_permissions = ["Get"] }
    }
  }

  expect_failures = [var.access_policies]
}

run "rejects_hsm_key_on_standard_sku" {
  command = plan

  variables {
    keys = { cmk = { key_type = "RSA-HSM" } }
  }

  expect_failures = [var.keys]
}

run "rejects_key_size_on_ec_key" {
  command = plan

  variables {
    keys = { signing = { key_type = "EC", key_size = 2048 } }
  }

  expect_failures = [var.keys]
}

run "rejects_diagnostic_setting_without_destination" {
  command = plan

  variables {
    diagnostic_settings = { audit = {} }
  }

  expect_failures = [var.diagnostic_settings]
}

run "rejects_invalid_name" {
  command = plan

  variables {
    name = "kv--double-hyphen"
  }

  expect_failures = [var.name]
}

run "rejects_short_soft_delete_retention" {
  command = plan

  variables {
    soft_delete_retention_days = 3
  }

  expect_failures = [var.soft_delete_retention_days]
}

run "rejects_invalid_lifetime_action" {
  command = plan

  variables {
    certificates = {
      app-tls = {
        policy = {
          subject          = "CN=app.example.com"
          lifetime_actions = [{ action_type = "AutoRenew", days_before_expiry = 30, lifetime_percentage = 80 }]
        }
      }
    }
  }

  expect_failures = [var.certificates]
}
