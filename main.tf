data "azurerm_client_config" "current" {}

locals {
  tenant_id = coalesce(var.tenant_id, data.azurerm_client_config.current.tenant_id)
}

# prevent_destroy cannot depend on a variable, so it would stop every caller
# from removing a vault. Purge protection, soft delete and the optional lock
# protect the data instead.
# tflint-ignore: azurerm_resources_missing_prevent_destroy
resource "azurerm_key_vault" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = local.tenant_id
  sku_name            = var.sku_name
  tags                = var.tags

  rbac_authorization_enabled = var.rbac_authorization_enabled
  purge_protection_enabled   = var.purge_protection_enabled
  soft_delete_retention_days = var.soft_delete_retention_days

  enabled_for_deployment          = var.enabled_for_deployment
  enabled_for_disk_encryption     = var.enabled_for_disk_encryption
  enabled_for_template_deployment = var.enabled_for_template_deployment

  public_network_access_enabled = var.public_network_access_enabled

  network_acls {
    bypass                     = var.network_acls.bypass
    default_action             = var.network_acls.default_action
    ip_rules                   = var.network_acls.ip_rules
    virtual_network_subnet_ids = var.network_acls.virtual_network_subnet_ids
  }
}

# Access policies are separate resources, so the vault's inline access_policy
# argument stays unset.
resource "azurerm_key_vault_access_policy" "this" {
  for_each = var.access_policies

  key_vault_id            = azurerm_key_vault.this.id
  tenant_id               = coalesce(each.value.tenant_id, local.tenant_id)
  object_id               = each.value.object_id
  application_id          = each.value.application_id
  key_permissions         = each.value.key_permissions
  secret_permissions      = each.value.secret_permissions
  certificate_permissions = each.value.certificate_permissions
  storage_permissions     = each.value.storage_permissions
}

resource "azurerm_role_assignment" "this" {
  for_each = var.role_assignments

  scope                                  = azurerm_key_vault.this.id
  principal_id                           = each.value.principal_id
  principal_type                         = each.value.principal_type
  role_definition_id                     = startswith(each.value.role_definition_id_or_name, "/") ? each.value.role_definition_id_or_name : null
  role_definition_name                   = startswith(each.value.role_definition_id_or_name, "/") ? null : each.value.role_definition_id_or_name
  description                            = each.value.description
  condition                              = each.value.condition
  condition_version                      = each.value.condition_version
  skip_service_principal_aad_check       = each.value.skip_service_principal_aad_check
  delegated_managed_identity_resource_id = each.value.delegated_managed_identity_resource_id
}

resource "azurerm_key_vault_secret" "this" {
  for_each = var.secrets

  name         = coalesce(each.value.name, each.key)
  key_vault_id = azurerm_key_vault.this.id

  # A value in secret_values_in_state is stored in the state; any other value is
  # write-only. Only the keys decide which, so the values stay sensitive.
  value            = lookup(var.secret_values_in_state, each.key, null)
  value_wo         = contains(nonsensitive(keys(var.secret_values_in_state)), each.key) ? null : lookup(var.secret_values, each.key, null)
  value_wo_version = contains(nonsensitive(keys(var.secret_values_in_state)), each.key) ? null : each.value.value_version
  content_type     = each.value.content_type
  expiration_date  = each.value.expiration_date
  not_before_date  = each.value.not_before_date
  tags             = each.value.tags

  # Data-plane writes need the access granted in the same run.
  depends_on = [
    azurerm_key_vault_access_policy.this,
    azurerm_role_assignment.this,
  ]
}

resource "azurerm_key_vault_key" "this" {
  for_each = var.keys

  name            = coalesce(each.value.name, each.key)
  key_vault_id    = azurerm_key_vault.this.id
  key_type        = each.value.key_type
  key_size        = each.value.key_size
  curve           = each.value.curve
  key_opts        = each.value.key_opts
  expiration_date = each.value.expiration_date
  not_before_date = each.value.not_before_date
  tags            = each.value.tags

  dynamic "rotation_policy" {
    for_each = each.value.rotation_policy == null ? [] : [each.value.rotation_policy]

    content {
      expire_after         = rotation_policy.value.expire_after
      notify_before_expiry = rotation_policy.value.notify_before_expiry

      dynamic "automatic" {
        for_each = rotation_policy.value.automatic == null ? [] : [rotation_policy.value.automatic]

        content {
          time_after_creation = automatic.value.time_after_creation
          time_before_expiry  = automatic.value.time_before_expiry
        }
      }
    }
  }

  dynamic "release_policy" {
    for_each = each.value.release_policy == null ? [] : [each.value.release_policy]

    content {
      json      = release_policy.value.json
      immutable = release_policy.value.immutable
    }
  }

  depends_on = [
    azurerm_key_vault_access_policy.this,
    azurerm_role_assignment.this,
  ]
}

resource "azurerm_key_vault_certificate" "this" {
  for_each = var.certificates

  name         = coalesce(each.value.name, each.key)
  key_vault_id = azurerm_key_vault.this.id
  tags         = each.value.tags

  # Only the keys decide whether to import; the contents stay sensitive.
  dynamic "certificate" {
    for_each = contains(nonsensitive(keys(var.certificate_imports)), each.key) ? [each.key] : []

    content {
      contents = var.certificate_imports[certificate.value].contents
      password = var.certificate_imports[certificate.value].password
    }
  }

  dynamic "certificate_policy" {
    for_each = each.value.policy == null ? [] : [each.value.policy]

    content {
      issuer_parameters {
        name = certificate_policy.value.issuer
      }

      key_properties {
        key_type   = certificate_policy.value.key_type
        key_size   = certificate_policy.value.key_size
        curve      = certificate_policy.value.curve
        exportable = certificate_policy.value.exportable
        reuse_key  = certificate_policy.value.reuse_key
      }

      secret_properties {
        content_type = certificate_policy.value.content_type
      }

      dynamic "lifetime_action" {
        for_each = certificate_policy.value.lifetime_actions

        content {
          action {
            action_type = lifetime_action.value.action_type
          }

          trigger {
            days_before_expiry  = lifetime_action.value.days_before_expiry
            lifetime_percentage = lifetime_action.value.lifetime_percentage
          }
        }
      }

      dynamic "x509_certificate_properties" {
        for_each = certificate_policy.value.subject == null ? [] : [certificate_policy.value]

        content {
          subject            = x509_certificate_properties.value.subject
          validity_in_months = x509_certificate_properties.value.validity_in_months
          key_usage          = x509_certificate_properties.value.key_usage
          extended_key_usage = x509_certificate_properties.value.extended_key_usage

          dynamic "subject_alternative_names" {
            for_each = length(concat(tolist(x509_certificate_properties.value.dns_names), tolist(x509_certificate_properties.value.emails), tolist(x509_certificate_properties.value.upns))) > 0 ? [x509_certificate_properties.value] : []

            content {
              dns_names = subject_alternative_names.value.dns_names
              emails    = subject_alternative_names.value.emails
              upns      = subject_alternative_names.value.upns
            }
          }
        }
      }
    }
  }

  depends_on = [
    azurerm_key_vault_access_policy.this,
    azurerm_role_assignment.this,
  ]
}

resource "azurerm_key_vault_certificate_contacts" "this" {
  count = length(var.certificate_contacts) > 0 ? 1 : 0

  key_vault_id = azurerm_key_vault.this.id

  dynamic "contact" {
    for_each = var.certificate_contacts

    content {
      email = contact.value.email
      name  = contact.value.name
      phone = contact.value.phone
    }
  }

  depends_on = [
    azurerm_key_vault_access_policy.this,
    azurerm_role_assignment.this,
  ]
}

resource "azurerm_key_vault_certificate_issuer" "this" {
  for_each = var.certificate_issuers

  name          = coalesce(each.value.name, each.key)
  key_vault_id  = azurerm_key_vault.this.id
  provider_name = each.value.provider_name
  org_id        = each.value.org_id
  account_id    = each.value.account_id
  password      = lookup(var.certificate_issuer_passwords, each.key, null)

  dynamic "admin" {
    for_each = each.value.admins

    content {
      email_address = admin.value.email_address
      first_name    = admin.value.first_name
      last_name     = admin.value.last_name
      phone         = admin.value.phone
    }
  }

  depends_on = [
    azurerm_key_vault_access_policy.this,
    azurerm_role_assignment.this,
  ]
}

resource "azurerm_private_endpoint" "this" {
  for_each = var.private_endpoints

  name                          = coalesce(each.value.name, "pep-${var.name}-${each.key}")
  resource_group_name           = coalesce(each.value.resource_group_name, var.resource_group_name)
  location                      = coalesce(each.value.location, var.location)
  subnet_id                     = each.value.subnet_resource_id
  custom_network_interface_name = each.value.network_interface_name
  edge_zone                     = each.value.edge_zone
  tags                          = coalesce(each.value.tags, var.tags)

  private_service_connection {
    name                           = coalesce(each.value.private_service_connection_name, "psc-${var.name}-${each.key}")
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = each.value.is_manual_connection
    request_message                = each.value.is_manual_connection ? each.value.request_message : null
  }

  dynamic "private_dns_zone_group" {
    for_each = length(each.value.private_dns_zone_resource_ids) > 0 ? [each.value] : []

    content {
      name                 = private_dns_zone_group.value.private_dns_zone_group_name
      private_dns_zone_ids = private_dns_zone_group.value.private_dns_zone_resource_ids
    }
  }

  dynamic "ip_configuration" {
    for_each = each.value.ip_configurations

    content {
      name               = coalesce(ip_configuration.value.name, ip_configuration.key)
      private_ip_address = ip_configuration.value.private_ip_address
      subresource_name   = "vault"
      member_name        = "default"
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  for_each = var.diagnostic_settings

  name                           = coalesce(each.value.name, "diag-${each.key}")
  target_resource_id             = azurerm_key_vault.this.id
  log_analytics_workspace_id     = each.value.workspace_resource_id
  log_analytics_destination_type = each.value.log_analytics_destination_type
  storage_account_id             = each.value.storage_account_resource_id
  eventhub_authorization_rule_id = each.value.event_hub_authorization_rule_resource_id
  eventhub_name                  = each.value.event_hub_name
  partner_solution_id            = each.value.partner_solution_resource_id

  dynamic "enabled_log" {
    for_each = each.value.log_categories

    content {
      category = enabled_log.value
    }
  }

  dynamic "enabled_log" {
    for_each = length(each.value.log_categories) > 0 ? [] : each.value.log_groups

    content {
      category_group = enabled_log.value
    }
  }

  dynamic "enabled_metric" {
    for_each = each.value.metric_categories

    content {
      category = enabled_metric.value
    }
  }
}

resource "azurerm_management_lock" "this" {
  count = var.lock == null ? 0 : 1

  name       = coalesce(var.lock.name, "lock-${var.lock.kind}")
  scope      = azurerm_key_vault.this.id
  lock_level = var.lock.kind
  notes      = var.lock.notes

  # A ReadOnly lock blocks writes to everything under the vault, so create the
  # lock last and remove it first.
  depends_on = [
    azurerm_key_vault_access_policy.this,
    azurerm_role_assignment.this,
    azurerm_key_vault_secret.this,
    azurerm_key_vault_key.this,
    azurerm_key_vault_certificate.this,
    azurerm_key_vault_certificate_contacts.this,
    azurerm_key_vault_certificate_issuer.this,
    azurerm_private_endpoint.this,
    azurerm_monitor_diagnostic_setting.this,
  ]
}
