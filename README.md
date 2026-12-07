# terraform-azurerm-key-vault

[![CI](https://github.com/Think-Cube/terraform-azurerm-key-vault/actions/workflows/module.yml/badge.svg)](https://github.com/Think-Cube/terraform-azurerm-key-vault/actions/workflows/module.yml)
[![Release](https://img.shields.io/github/v/release/Think-Cube/terraform-azurerm-key-vault)](https://github.com/Think-Cube/terraform-azurerm-key-vault/releases)
[![License](https://img.shields.io/github/license/Think-Cube/terraform-azurerm-key-vault)](LICENSE)

Terraform module for an Azure Key Vault, with RBAC or access policies, network rules, private endpoints, secrets, keys, certificates and certificate issuers, diagnostic settings, a management lock and role assignments.

## Usage

```hcl
module "key_vault" {
  source = "git::https://github.com/Think-Cube/terraform-azurerm-key-vault.git?ref=v1.0.1"

  name                = "kv-app-prod-weu"
  resource_group_name = "rg-app-prod-weu"
  location            = "westeurope"

  private_endpoints = {
    primary = {
      subnet_resource_id            = azurerm_subnet.private_endpoints.id
      private_dns_zone_resource_ids = [azurerm_private_dns_zone.key_vault.id]
    }
  }

  role_assignments = {
    app = {
      role_definition_id_or_name = "Key Vault Secrets User"
      principal_id               = module.app_identity.principal_id
      principal_type             = "ServicePrincipal"
    }
  }
}
```

Pin `ref` to a release tag. Dependabot's `terraform` ecosystem proposes new releases of modules sourced this way.

The module does not configure the `azurerm` provider; configure it in your root module.

### Defaults

- **Azure RBAC** authorizes data access, and the vault has purge protection and 90 days of soft delete. A deleted vault keeps its name until the retention ends.
- **The public endpoint is off.** Reach the vault through `private_endpoints`. Projects without a private network turn `public_network_access_enabled` on and list their addresses in `network_acls.ip_rules`; anything else is denied.
- Virtual machines, disk encryption and Resource Manager deployments cannot read the vault until `enabled_for_*` turns them on.

Terraform itself must reach the vault to manage secrets, keys and certificates: run it from a network that reaches the private endpoint, or from an address in `network_acls`.

### RBAC or access policies

With `rbac_authorization_enabled = true`, the default, grant data access with `role_assignments`, such as `Key Vault Secrets User` for applications and `Key Vault Administrator` or `Key Vault Secrets Officer` for the deployer. Set `rbac_authorization_enabled = false` and use `access_policies` where Azure RBAC is not an option yet; `role_assignments` then grant only management access, such as `Reader`.

New permissions can take a few minutes to apply. If creating secrets right after granting access fails with `403 Forbidden`, run `terraform apply` again.

### Secrets without values in the state

Secret values are write-only: they go from `secret_values` straight to the vault and stay out of the plan and the state. `secret_values` is ephemeral, so it takes values from variables or ephemeral resources:

```hcl
ephemeral "random_password" "database" {
  length = 32
}

module "key_vault" {
  # ...
  secrets = {
    database-password = { content_type = "password", expiration_date = "2027-12-31T00:00:00Z" }
  }
  secret_values = {
    database-password = ephemeral.random_password.database.result
  }
}
```

Terraform cannot see the stored value, so it writes a new one only when `value_version` of the secret increases. Where Terraform should detect and revert changes made outside it, put the value in `secret_values_in_state` instead; it is then kept in the state.

### Keys and certificates

`keys` creates RSA or EC keys, HSM-protected with the premium SKU, with an optional rotation policy. Use the versionless `key_ids` output for customer-managed keys so services follow rotations.

`certificates` generates certificates from a `policy`, self-signed by default or through an issuer, and renews them 30 days before expiry. `certificate_issuers` registers DigiCert, GlobalSign or OneCert accounts to issue publicly trusted certificates, with their passwords in `certificate_issuer_passwords`. A certificate with the same key in `certificate_imports` is imported instead; like `secret_values_in_state`, imported contents end up in the state. `certificate_contacts` receive Key Vault's emails about certificate events.

More in [examples](examples):

- [basic](examples/basic): a vault for a small project, reached over the public endpoint from listed addresses.
- [complete](examples/complete): a production vault behind a private endpoint, with an audit log, a write-only secret, a rotating key, a renewing certificate and an application identity.
- [access-policies](examples/access-policies): a vault with the access policy model.

## Development

The module is tested with `terraform test` against a mocked `azurerm` provider, so no Azure subscription is needed:

```bash
terraform fmt -recursive
terraform init -backend=false
terraform test
terraform-docs .
```

Pull requests also run TFLint with the azurerm ruleset, a Trivy misconfiguration scan and the tests on the oldest and newest supported Terraform versions.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.14 |
| azurerm | >= 5.0, < 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| azurerm | >= 5.0, < 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_key_vault.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault) | resource |
| [azurerm_key_vault_access_policy.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault_access_policy) | resource |
| [azurerm_key_vault_certificate.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault_certificate) | resource |
| [azurerm_key_vault_certificate_contacts.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault_certificate_contacts) | resource |
| [azurerm_key_vault_certificate_issuer.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault_certificate_issuer) | resource |
| [azurerm_key_vault_key.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault_key) | resource |
| [azurerm_key_vault_secret.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault_secret) | resource |
| [azurerm_management_lock.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/management_lock) | resource |
| [azurerm_monitor_diagnostic_setting.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
| [azurerm_private_endpoint.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |
| [azurerm_role_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_client_config.current](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| location | Azure region of the vault, such as `westeurope`. | `string` | n/a | yes |
| name | Name of the vault, globally unique. Changing it creates a new vault; a deleted vault keeps its name until it is purged. | `string` | n/a | yes |
| resource_group_name | Name of the resource group to create the vault in. | `string` | n/a | yes |
| access_policies | Access policies, used when `rbac_authorization_enabled` is `false`, keyed by any name that stays stable:<br/>- `object_id`: object ID of the user, group, service principal or managed identity.<br/>- `tenant_id`: defaults to the vault's tenant.<br/>- `application_id`: client ID of an application, for compound identities.<br/>- `key_permissions`, `secret_permissions`, `certificate_permissions`, `storage_permissions`: permissions such as `Get` and `List`. | <pre>map(object({<br/>    object_id               = string<br/>    tenant_id               = optional(string)<br/>    application_id          = optional(string)<br/>    key_permissions         = optional(list(string), [])<br/>    secret_permissions      = optional(list(string), [])<br/>    certificate_permissions = optional(list(string), [])<br/>    storage_permissions     = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| certificate_contacts | Contacts that Key Vault emails about certificate events, such as upcoming expiry: `email`, and optionally `name` and `phone`. | <pre>list(object({<br/>    email = string<br/>    name  = optional(string)<br/>    phone = optional(string)<br/>  }))</pre> | `[]` | no |
| certificate_imports | Certificates to import, by the keys of `certificates`: `contents` is the base64-encoded PFX or the PEM text, `password` the PFX password. Unlike secrets, the provider keeps these in the Terraform state. | <pre>map(object({<br/>    contents = string<br/>    password = optional(string)<br/>  }))</pre> | `{}` | no |
| certificate_issuer_passwords | Account passwords at the certificate authorities, by the keys of `certificate_issuers`. The provider keeps them in the Terraform state. | `map(string)` | `{}` | no |
| certificate_issuers | Third-party certificate authorities that `certificates` can name as `issuer`, keyed by any name that stays stable:<br/>- `provider_name`: `DigiCert`, `GlobalSign`, `OneCertV2-PrivateCA`, `OneCertV2-PublicCA` or `SslAdminV2`.<br/>- `name`: issuer name used in certificate policies; defaults to the key.<br/>- `account_id` and `org_id` at the certificate authority; the password goes in `certificate_issuer_passwords`.<br/>- `admins`: contacts at your organization, with `email_address` and optionally `first_name`, `last_name` and `phone`. | <pre>map(object({<br/>    provider_name = string<br/>    name          = optional(string)<br/>    account_id    = optional(string)<br/>    org_id        = optional(string)<br/>    admins = optional(list(object({<br/>      email_address = string<br/>      first_name    = optional(string)<br/>      last_name     = optional(string)<br/>      phone         = optional(string)<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| certificates | Certificates in the vault, keyed by any name that stays stable. A certificate is generated from `policy`, or imported when `certificate_imports` has the same key:<br/>- `name`: certificate name; defaults to the key.<br/>- `tags`.<br/>- `policy`: how the certificate is issued and renewed:<br/>  - `issuer`: `Self` (default), `Unknown` for a CSR signed outside, or the name of an issuer configured in the vault.<br/>  - `subject`, such as `CN=app.example.com`, `dns_names`, `emails`, `upns` and `validity_in_months` (default 12).<br/>  - `key_type` (default `RSA`), `key_size` (default 2048), `curve`, `exportable` and `reuse_key` (default `true`).<br/>  - `content_type`: `application/x-pkcs12` (default) or `application/x-pem-file`.<br/>  - `key_usage` and `extended_key_usage`: default to a TLS server certificate.<br/>  - `lifetime_actions`: default to renewing 30 days before expiry. | <pre>map(object({<br/>    name = optional(string)<br/>    tags = optional(map(string))<br/>    policy = optional(object({<br/>      issuer             = optional(string, "Self")<br/>      subject            = optional(string)<br/>      dns_names          = optional(set(string), [])<br/>      emails             = optional(set(string), [])<br/>      upns               = optional(set(string), [])<br/>      validity_in_months = optional(number, 12)<br/>      key_type           = optional(string, "RSA")<br/>      key_size           = optional(number, 2048)<br/>      curve              = optional(string)<br/>      exportable         = optional(bool, true)<br/>      reuse_key          = optional(bool, true)<br/>      content_type       = optional(string, "application/x-pkcs12")<br/>      key_usage          = optional(set(string), ["digitalSignature", "keyEncipherment"])<br/>      extended_key_usage = optional(list(string), ["1.3.6.1.5.5.7.3.1"])<br/>      lifetime_actions = optional(list(object({<br/>        action_type         = string<br/>        days_before_expiry  = optional(number)<br/>        lifetime_percentage = optional(number)<br/>      })), [{ action_type = "AutoRenew", days_before_expiry = 30 }])<br/>    }))<br/>  }))</pre> | `{}` | no |
| diagnostic_settings | Diagnostic settings of the vault, keyed by any name that stays stable. The audit log records every access to secrets, keys and certificates:<br/>- `name`: setting name; defaults to `diag-<key>`.<br/>- `workspace_resource_id`, `storage_account_resource_id`, `event_hub_authorization_rule_resource_id`, `event_hub_name`, `partner_solution_resource_id`: destinations; set at least one.<br/>- `log_categories`: log categories such as `AuditEvent`; when empty, `log_groups` is used.<br/>- `log_groups`: log category groups; defaults to `allLogs`.<br/>- `metric_categories`: defaults to `AllMetrics`.<br/>- `log_analytics_destination_type`: `Dedicated` or `AzureDiagnostics`; Key Vault writes to `AzureDiagnostics` either way. | <pre>map(object({<br/>    name                                     = optional(string)<br/>    workspace_resource_id                    = optional(string)<br/>    storage_account_resource_id              = optional(string)<br/>    event_hub_authorization_rule_resource_id = optional(string)<br/>    event_hub_name                           = optional(string)<br/>    partner_solution_resource_id             = optional(string)<br/>    log_categories                           = optional(set(string), [])<br/>    log_groups                               = optional(set(string), ["allLogs"])<br/>    metric_categories                        = optional(set(string), ["AllMetrics"])<br/>    log_analytics_destination_type           = optional(string)<br/>  }))</pre> | `{}` | no |
| enabled_for_deployment | Let Azure Virtual Machines retrieve certificates stored as secrets. | `bool` | `false` | no |
| enabled_for_disk_encryption | Let Azure Disk Encryption retrieve secrets and unwrap keys. | `bool` | `false` | no |
| enabled_for_template_deployment | Let Azure Resource Manager deployments retrieve secrets. | `bool` | `false` | no |
| keys | Keys created in the vault, keyed by any name that stays stable:<br/>- `name`: key name; defaults to the key.<br/>- `key_type`: `RSA` or `EC`, or `RSA-HSM` and `EC-HSM` with the premium SKU.<br/>- `key_size`: 2048, 3072 or 4096 for RSA keys. `curve`: `P-256`, `P-384`, `P-521` or `P-256K` for EC keys.<br/>- `key_opts`: operations, such as `encrypt`, `decrypt`, `sign`, `verify`, `wrapKey` and `unwrapKey`.<br/>- `expiration_date`, `not_before_date` (RFC 3339), `tags`.<br/>- `rotation_policy`: `expire_after` and `notify_before_expiry` as ISO 8601 durations such as `P90D`, and `automatic` rotation after `time_after_creation` or `time_before_expiry`.<br/>- `release_policy`: secure key release policy as JSON, for confidential computing. | <pre>map(object({<br/>    name            = optional(string)<br/>    key_type        = optional(string, "RSA")<br/>    key_size        = optional(number)<br/>    curve           = optional(string)<br/>    key_opts        = optional(list(string), ["decrypt", "encrypt", "sign", "unwrapKey", "verify", "wrapKey"])<br/>    expiration_date = optional(string)<br/>    not_before_date = optional(string)<br/>    tags            = optional(map(string))<br/>    rotation_policy = optional(object({<br/>      expire_after         = optional(string)<br/>      notify_before_expiry = optional(string)<br/>      automatic = optional(object({<br/>        time_after_creation = optional(string)<br/>        time_before_expiry  = optional(string)<br/>      }))<br/>    }))<br/>    release_policy = optional(object({<br/>      json      = string<br/>      immutable = optional(bool)<br/>    }))<br/>  }))</pre> | `{}` | no |
| lock | Management lock on the vault:<br/>- `kind`: `CanNotDelete` or `ReadOnly`. ReadOnly also blocks changes to secrets, keys and certificates through Terraform.<br/>- `name`: lock name; defaults to `lock-<kind>`.<br/>- `notes`: why the lock exists. | <pre>object({<br/>    kind  = string<br/>    name  = optional(string)<br/>    notes = optional(string)<br/>  })</pre> | `null` | no |
| network_acls | Network rules of the public endpoint:<br/>- `default_action`: `Deny` (default) or `Allow` for traffic no rule matches.<br/>- `bypass`: `AzureServices` (default) lets trusted Azure services through, `None` does not.<br/>- `ip_rules`: public IP addresses or CIDR ranges allowed in.<br/>- `virtual_network_subnet_ids`: subnets with the `Microsoft.KeyVault` service endpoint allowed in. | <pre>object({<br/>    default_action             = optional(string, "Deny")<br/>    bypass                     = optional(string, "AzureServices")<br/>    ip_rules                   = optional(set(string), [])<br/>    virtual_network_subnet_ids = optional(set(string), [])<br/>  })</pre> | `{}` | no |
| private_endpoints | Private endpoints of the vault, keyed by any name that stays stable:<br/>- `subnet_resource_id`: subnet the endpoint is placed in.<br/>- `private_dns_zone_resource_ids`: IDs of `privatelink.vaultcore.azure.net` zones to register the endpoint in.<br/>- `name`, `private_service_connection_name`, `network_interface_name`, `private_dns_zone_group_name`: default to names derived from the vault.<br/>- `ip_configurations`: static private IP addresses, by name.<br/>- `is_manual_connection`: request approval from the vault owner instead of connecting at once, with `request_message`; for vaults in other subscriptions or tenants.<br/>- `edge_zone`: Azure Extended Zone of the endpoint.<br/>- `location`, `resource_group_name`, `tags`: default to the vault's. | <pre>map(object({<br/>    subnet_resource_id              = string<br/>    private_dns_zone_resource_ids   = optional(set(string), [])<br/>    private_dns_zone_group_name     = optional(string, "default")<br/>    name                            = optional(string)<br/>    private_service_connection_name = optional(string)<br/>    network_interface_name          = optional(string)<br/>    is_manual_connection            = optional(bool, false)<br/>    request_message                 = optional(string)<br/>    edge_zone                       = optional(string)<br/>    location                        = optional(string)<br/>    resource_group_name             = optional(string)<br/>    tags                            = optional(map(string))<br/>    ip_configurations = optional(map(object({<br/>      name               = optional(string)<br/>      private_ip_address = string<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| public_network_access_enabled | Allow access over the public endpoint, filtered by `network_acls`. Off by default; reach the vault through private endpoints, or turn it on and allow your addresses in `network_acls`. | `bool` | `false` | no |
| purge_protection_enabled | Prevent deleted vaults and objects from being purged before the retention period ends. It cannot be turned off once on. | `bool` | `true` | no |
| rbac_authorization_enabled | Authorize data access with Azure RBAC (`true`, recommended) or with access policies (`false`, see `access_policies`). Changing it needs `Microsoft.Authorization/roleAssignments/write`, as in Owner or User Access Administrator. | `bool` | `true` | no |
| role_assignments | Role assignments on the vault, keyed by any name that stays stable. With RBAC they grant data access, such as `Key Vault Secrets User`; with access policies only management access, such as `Reader`:<br/>- `role_definition_id_or_name`: built-in role name, or a role definition ID starting with `/`.<br/>- `principal_id`: object ID of the user, group, service principal or managed identity.<br/>- `principal_type`: `User`, `Group` or `ServicePrincipal`. Set it for principals created in the same run to avoid replication delays.<br/>- `description`, `condition`, `condition_version`: optional description and ABAC condition.<br/>- `skip_service_principal_aad_check`: skip the Entra ID check for a service principal created in the same run.<br/>- `delegated_managed_identity_resource_id`: managed identity for cross-tenant scenarios. | <pre>map(object({<br/>    role_definition_id_or_name             = string<br/>    principal_id                           = string<br/>    principal_type                         = optional(string)<br/>    description                            = optional(string)<br/>    condition                              = optional(string)<br/>    condition_version                      = optional(string)<br/>    skip_service_principal_aad_check       = optional(bool, false)<br/>    delegated_managed_identity_resource_id = optional(string)<br/>  }))</pre> | `{}` | no |
| secret_values | Values of the `secrets`, by the same keys. Ephemeral and write-only: pass them from a variable or an ephemeral resource, and they stay out of the plan and state. | `map(string)` | `{}` | no |
| secret_values_in_state | Values of `secrets` that Terraform keeps in the state, by the same keys, so it can detect and revert changes made outside Terraform. Prefer `secret_values`, which keeps values out of the state; a key here takes precedence over `secret_values`. | `map(string)` | `{}` | no |
| secrets | Secrets created in the vault, keyed by any name that stays stable. Values from `secret_values` are write-only and never stored in the Terraform state; values from `secret_values_in_state` are:<br/>- `name`: secret name; defaults to the key.<br/>- `value_version`: increase it to write a new value from `secret_values`; ignored for `secret_values_in_state`.<br/>- `content_type`, `expiration_date`, `not_before_date` (RFC 3339, such as `2027-01-01T00:00:00Z`), `tags`. | <pre>map(object({<br/>    name            = optional(string)<br/>    value_version   = optional(number, 1)<br/>    content_type    = optional(string)<br/>    expiration_date = optional(string)<br/>    not_before_date = optional(string)<br/>    tags            = optional(map(string))<br/>  }))</pre> | `{}` | no |
| sku_name | `standard`, or `premium` for HSM-protected keys. | `string` | `"standard"` | no |
| soft_delete_retention_days | Days that deleted vaults and objects are kept, 7-90. It can be set only when the vault is created. | `number` | `90` | no |
| tags | Tags assigned to the vault and, unless they set their own, its private endpoints. | `map(string)` | `{}` | no |
| tenant_id | Microsoft Entra tenant that authenticates requests to the vault. Defaults to the tenant of the provider. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| access_policy_ids | IDs of the access policies, by the keys of `access_policies`. |
| certificate_ids | Versionless IDs of the certificates, by the keys of `certificates`. |
| certificate_issuer_ids | IDs of the certificate issuers, by the keys of `certificate_issuers`. |
| certificate_secret_ids | Versionless secret IDs of the certificates, by the keys of `certificates`, for App Service, Application Gateway and Front Door. |
| id | Resource ID of the vault, for role assignments and diagnostic settings. |
| key_ids | Versionless IDs of the keys, by the keys of `keys`, for customer-managed keys that rotate automatically. |
| name | Name of the vault. |
| private_endpoints | Private endpoints by the keys of `private_endpoints`: `id` and the `private_ip_address` of the connection. |
| resource | The whole `azurerm_key_vault` resource, for attributes without a dedicated output. |
| role_assignment_ids | IDs of the role assignments, by the keys of `role_assignments`. |
| secret_ids | Versionless IDs of the secrets, by the keys of `secrets`, for Key Vault references that follow the latest version. |
| vault_uri | URI of the vault, such as `https://kv-app.vault.azure.net/`, for applications and SDKs. |
<!-- END_TF_DOCS -->

## License

This project is licensed under the [MIT License](LICENSE).
