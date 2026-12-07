variable "name" {
  description = "Name of the vault, globally unique. Changing it creates a new vault; a deleted vault keeps its name until it is purged."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{1,22}[a-zA-Z0-9]$", var.name)) && !strcontains(var.name, "--")
    error_message = "The name must be 3-24 letters, digits or hyphens, start with a letter, end with a letter or digit and contain no consecutive hyphens."
  }
}

variable "resource_group_name" {
  description = "Name of the resource group to create the vault in."
  type        = string
  nullable    = false
}

variable "location" {
  description = "Azure region of the vault, such as `westeurope`."
  type        = string
  nullable    = false
}

variable "tags" {
  description = "Tags assigned to the vault and, unless they set their own, its private endpoints."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "tenant_id" {
  description = "Microsoft Entra tenant that authenticates requests to the vault. Defaults to the tenant of the provider."
  type        = string
  default     = null
}

variable "sku_name" {
  description = "`standard`, or `premium` for HSM-protected keys."
  type        = string
  default     = "standard"
  nullable    = false

  validation {
    condition     = contains(["standard", "premium"], var.sku_name)
    error_message = "sku_name must be standard or premium."
  }
}

variable "rbac_authorization_enabled" {
  description = "Authorize data access with Azure RBAC (`true`, recommended) or with access policies (`false`, see `access_policies`). Changing it needs `Microsoft.Authorization/roleAssignments/write`, as in Owner or User Access Administrator."
  type        = bool
  default     = true
  nullable    = false
}

variable "purge_protection_enabled" {
  description = "Prevent deleted vaults and objects from being purged before the retention period ends. It cannot be turned off once on."
  type        = bool
  default     = true
  nullable    = false
}

variable "soft_delete_retention_days" {
  description = "Days that deleted vaults and objects are kept, 7-90. It can be set only when the vault is created."
  type        = number
  default     = 90
  nullable    = false

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

variable "enabled_for_deployment" {
  description = "Let Azure Virtual Machines retrieve certificates stored as secrets."
  type        = bool
  default     = false
  nullable    = false
}

variable "enabled_for_disk_encryption" {
  description = "Let Azure Disk Encryption retrieve secrets and unwrap keys."
  type        = bool
  default     = false
  nullable    = false
}

variable "enabled_for_template_deployment" {
  description = "Let Azure Resource Manager deployments retrieve secrets."
  type        = bool
  default     = false
  nullable    = false
}

variable "public_network_access_enabled" {
  description = "Allow access over the public endpoint, filtered by `network_acls`. Off by default; reach the vault through private endpoints, or turn it on and allow your addresses in `network_acls`."
  type        = bool
  default     = false
  nullable    = false
}

variable "network_acls" {
  description = <<-EOT
    Network rules of the public endpoint:
    - `default_action`: `Deny` (default) or `Allow` for traffic no rule matches.
    - `bypass`: `AzureServices` (default) lets trusted Azure services through, `None` does not.
    - `ip_rules`: public IP addresses or CIDR ranges allowed in.
    - `virtual_network_subnet_ids`: subnets with the `Microsoft.KeyVault` service endpoint allowed in.
  EOT
  type = object({
    default_action             = optional(string, "Deny")
    bypass                     = optional(string, "AzureServices")
    ip_rules                   = optional(set(string), [])
    virtual_network_subnet_ids = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["Allow", "Deny"], var.network_acls.default_action) && contains(["AzureServices", "None"], var.network_acls.bypass)
    error_message = "network_acls.default_action must be Allow or Deny, and network_acls.bypass AzureServices or None."
  }
}

variable "access_policies" {
  description = <<-EOT
    Access policies, used when `rbac_authorization_enabled` is `false`, keyed by any name that stays stable:
    - `object_id`: object ID of the user, group, service principal or managed identity.
    - `tenant_id`: defaults to the vault's tenant.
    - `application_id`: client ID of an application, for compound identities.
    - `key_permissions`, `secret_permissions`, `certificate_permissions`, `storage_permissions`: permissions such as `Get` and `List`.
  EOT
  type = map(object({
    object_id               = string
    tenant_id               = optional(string)
    application_id          = optional(string)
    key_permissions         = optional(list(string), [])
    secret_permissions      = optional(list(string), [])
    certificate_permissions = optional(list(string), [])
    storage_permissions     = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.access_policies) == 0 || !var.rbac_authorization_enabled
    error_message = "access_policies need rbac_authorization_enabled = false; with RBAC, grant data access through role_assignments."
  }

  validation {
    condition     = length(var.access_policies) <= 1024
    error_message = "A vault takes at most 1024 access policies."
  }
}

variable "role_assignments" {
  description = <<-EOT
    Role assignments on the vault, keyed by any name that stays stable. With RBAC they grant data access, such as `Key Vault Secrets User`; with access policies only management access, such as `Reader`:
    - `role_definition_id_or_name`: built-in role name, or a role definition ID starting with `/`.
    - `principal_id`: object ID of the user, group, service principal or managed identity.
    - `principal_type`: `User`, `Group` or `ServicePrincipal`. Set it for principals created in the same run to avoid replication delays.
    - `description`, `condition`, `condition_version`: optional description and ABAC condition.
    - `skip_service_principal_aad_check`: skip the Entra ID check for a service principal created in the same run.
    - `delegated_managed_identity_resource_id`: managed identity for cross-tenant scenarios.
  EOT
  type = map(object({
    role_definition_id_or_name             = string
    principal_id                           = string
    principal_type                         = optional(string)
    description                            = optional(string)
    condition                              = optional(string)
    condition_version                      = optional(string)
    skip_service_principal_aad_check       = optional(bool, false)
    delegated_managed_identity_resource_id = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for assignment in values(var.role_assignments) :
      assignment.principal_type == null || contains(["User", "Group", "ServicePrincipal"], coalesce(assignment.principal_type, "-"))
    ])
    error_message = "principal_type must be User, Group or ServicePrincipal."
  }
}

variable "secrets" {
  description = <<-EOT
    Secrets created in the vault, keyed by any name that stays stable. Values from `secret_values` are write-only and never stored in the Terraform state; values from `secret_values_in_state` are:
    - `name`: secret name; defaults to the key.
    - `value_version`: increase it to write a new value from `secret_values`; ignored for `secret_values_in_state`.
    - `content_type`, `expiration_date`, `not_before_date` (RFC 3339, such as `2027-01-01T00:00:00Z`), `tags`.
  EOT
  type = map(object({
    name            = optional(string)
    value_version   = optional(number, 1)
    content_type    = optional(string)
    expiration_date = optional(string)
    not_before_date = optional(string)
    tags            = optional(map(string))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, secret in var.secrets : can(regex("^[a-zA-Z0-9-]{1,127}$", coalesce(secret.name, key)))])
    error_message = "A secret name must be 1-127 letters, digits or hyphens."
  }
}

variable "secret_values" {
  description = "Values of the `secrets`, by the same keys. Ephemeral and write-only: pass them from a variable or an ephemeral resource, and they stay out of the plan and state."
  type        = map(string)
  default     = {}
  nullable    = false
  sensitive   = true
  ephemeral   = true
}

variable "secret_values_in_state" {
  description = "Values of `secrets` that Terraform keeps in the state, by the same keys, so it can detect and revert changes made outside Terraform. Prefer `secret_values`, which keeps values out of the state; a key here takes precedence over `secret_values`."
  type        = map(string)
  default     = {}
  nullable    = false
  sensitive   = true
}

variable "keys" {
  description = <<-EOT
    Keys created in the vault, keyed by any name that stays stable:
    - `name`: key name; defaults to the key.
    - `key_type`: `RSA` or `EC`, or `RSA-HSM` and `EC-HSM` with the premium SKU.
    - `key_size`: 2048, 3072 or 4096 for RSA keys. `curve`: `P-256`, `P-384`, `P-521` or `P-256K` for EC keys.
    - `key_opts`: operations, such as `encrypt`, `decrypt`, `sign`, `verify`, `wrapKey` and `unwrapKey`.
    - `expiration_date`, `not_before_date` (RFC 3339), `tags`.
    - `rotation_policy`: `expire_after` and `notify_before_expiry` as ISO 8601 durations such as `P90D`, and `automatic` rotation after `time_after_creation` or `time_before_expiry`.
    - `release_policy`: secure key release policy as JSON, for confidential computing.
  EOT
  type = map(object({
    name            = optional(string)
    key_type        = optional(string, "RSA")
    key_size        = optional(number)
    curve           = optional(string)
    key_opts        = optional(list(string), ["decrypt", "encrypt", "sign", "unwrapKey", "verify", "wrapKey"])
    expiration_date = optional(string)
    not_before_date = optional(string)
    tags            = optional(map(string))
    rotation_policy = optional(object({
      expire_after         = optional(string)
      notify_before_expiry = optional(string)
      automatic = optional(object({
        time_after_creation = optional(string)
        time_before_expiry  = optional(string)
      }))
    }))
    release_policy = optional(object({
      json      = string
      immutable = optional(bool)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in values(var.keys) : contains(["RSA", "RSA-HSM", "EC", "EC-HSM"], coalesce(key.key_type, "RSA"))])
    error_message = "key_type must be RSA, RSA-HSM, EC or EC-HSM."
  }

  validation {
    condition     = alltrue([for key in values(var.keys) : !endswith(coalesce(key.key_type, "RSA"), "-HSM")]) || var.sku_name == "premium"
    error_message = "HSM-protected keys need sku_name = premium."
  }

  validation {
    condition = alltrue([
      for key in values(var.keys) :
      startswith(coalesce(key.key_type, "RSA"), "RSA") ? key.curve == null : key.key_size == null
    ])
    error_message = "Set key_size only for RSA keys and curve only for EC keys."
  }

  validation {
    condition     = alltrue([for name, key in var.keys : can(regex("^[a-zA-Z0-9-]{1,127}$", coalesce(key.name, name)))])
    error_message = "A key name must be 1-127 letters, digits or hyphens."
  }
}

variable "certificates" {
  description = <<-EOT
    Certificates in the vault, keyed by any name that stays stable. A certificate is generated from `policy`, or imported when `certificate_imports` has the same key:
    - `name`: certificate name; defaults to the key.
    - `tags`.
    - `policy`: how the certificate is issued and renewed:
      - `issuer`: `Self` (default), `Unknown` for a CSR signed outside, or the name of an issuer configured in the vault.
      - `subject`, such as `CN=app.example.com`, `dns_names`, `emails`, `upns` and `validity_in_months` (default 12).
      - `key_type` (default `RSA`), `key_size` (default 2048), `curve`, `exportable` and `reuse_key` (default `true`).
      - `content_type`: `application/x-pkcs12` (default) or `application/x-pem-file`.
      - `key_usage` and `extended_key_usage`: default to a TLS server certificate.
      - `lifetime_actions`: default to renewing 30 days before expiry.
  EOT
  type = map(object({
    name = optional(string)
    tags = optional(map(string))
    policy = optional(object({
      issuer             = optional(string, "Self")
      subject            = optional(string)
      dns_names          = optional(set(string), [])
      emails             = optional(set(string), [])
      upns               = optional(set(string), [])
      validity_in_months = optional(number, 12)
      key_type           = optional(string, "RSA")
      key_size           = optional(number, 2048)
      curve              = optional(string)
      exportable         = optional(bool, true)
      reuse_key          = optional(bool, true)
      content_type       = optional(string, "application/x-pkcs12")
      key_usage          = optional(set(string), ["digitalSignature", "keyEncipherment"])
      extended_key_usage = optional(list(string), ["1.3.6.1.5.5.7.3.1"])
      lifetime_actions = optional(list(object({
        action_type         = string
        days_before_expiry  = optional(number)
        lifetime_percentage = optional(number)
      })), [{ action_type = "AutoRenew", days_before_expiry = 30 }])
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, certificate in var.certificates : can(regex("^[a-zA-Z0-9-]{1,127}$", coalesce(certificate.name, name)))])
    error_message = "A certificate name must be 1-127 letters, digits or hyphens."
  }

  validation {
    condition = alltrue([
      for certificate in values(var.certificates) :
      certificate.policy == null || contains(["application/x-pkcs12", "application/x-pem-file"], try(certificate.policy.content_type, ""))
    ])
    error_message = "A certificate content_type must be application/x-pkcs12 or application/x-pem-file."
  }

  validation {
    condition = alltrue(flatten([
      for certificate in values(var.certificates) : [
        for action in try(certificate.policy.lifetime_actions, []) :
        contains(["AutoRenew", "EmailContacts"], action.action_type) && ((action.days_before_expiry == null) != (action.lifetime_percentage == null))
      ]
    ]))
    error_message = "A lifetime action must be AutoRenew or EmailContacts, with either days_before_expiry or lifetime_percentage."
  }
}

variable "certificate_imports" {
  description = "Certificates to import, by the keys of `certificates`: `contents` is the base64-encoded PFX or the PEM text, `password` the PFX password. Unlike secrets, the provider keeps these in the Terraform state."
  type = map(object({
    contents = string
    password = optional(string)
  }))
  default   = {}
  nullable  = false
  sensitive = true
}

variable "certificate_contacts" {
  description = "Contacts that Key Vault emails about certificate events, such as upcoming expiry: `email`, and optionally `name` and `phone`."
  type = list(object({
    email = string
    name  = optional(string)
    phone = optional(string)
  }))
  default  = []
  nullable = false
}

variable "certificate_issuers" {
  description = <<-EOT
    Third-party certificate authorities that `certificates` can name as `issuer`, keyed by any name that stays stable:
    - `provider_name`: `DigiCert`, `GlobalSign`, `OneCertV2-PrivateCA`, `OneCertV2-PublicCA` or `SslAdminV2`.
    - `name`: issuer name used in certificate policies; defaults to the key.
    - `account_id` and `org_id` at the certificate authority; the password goes in `certificate_issuer_passwords`.
    - `admins`: contacts at your organization, with `email_address` and optionally `first_name`, `last_name` and `phone`.
  EOT
  type = map(object({
    provider_name = string
    name          = optional(string)
    account_id    = optional(string)
    org_id        = optional(string)
    admins = optional(list(object({
      email_address = string
      first_name    = optional(string)
      last_name     = optional(string)
      phone         = optional(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for issuer in values(var.certificate_issuers) : contains(["DigiCert", "GlobalSign", "OneCertV2-PrivateCA", "OneCertV2-PublicCA", "SslAdminV2"], issuer.provider_name)])
    error_message = "A certificate issuer provider_name must be DigiCert, GlobalSign, OneCertV2-PrivateCA, OneCertV2-PublicCA or SslAdminV2."
  }
}

variable "certificate_issuer_passwords" {
  description = "Account passwords at the certificate authorities, by the keys of `certificate_issuers`. The provider keeps them in the Terraform state."
  type        = map(string)
  default     = {}
  nullable    = false
  sensitive   = true
}

variable "private_endpoints" {
  description = <<-EOT
    Private endpoints of the vault, keyed by any name that stays stable:
    - `subnet_resource_id`: subnet the endpoint is placed in.
    - `private_dns_zone_resource_ids`: IDs of `privatelink.vaultcore.azure.net` zones to register the endpoint in.
    - `name`, `private_service_connection_name`, `network_interface_name`, `private_dns_zone_group_name`: default to names derived from the vault.
    - `ip_configurations`: static private IP addresses, by name.
    - `is_manual_connection`: request approval from the vault owner instead of connecting at once, with `request_message`; for vaults in other subscriptions or tenants.
    - `edge_zone`: Azure Extended Zone of the endpoint.
    - `location`, `resource_group_name`, `tags`: default to the vault's.
  EOT
  type = map(object({
    subnet_resource_id              = string
    private_dns_zone_resource_ids   = optional(set(string), [])
    private_dns_zone_group_name     = optional(string, "default")
    name                            = optional(string)
    private_service_connection_name = optional(string)
    network_interface_name          = optional(string)
    is_manual_connection            = optional(bool, false)
    request_message                 = optional(string)
    edge_zone                       = optional(string)
    location                        = optional(string)
    resource_group_name             = optional(string)
    tags                            = optional(map(string))
    ip_configurations = optional(map(object({
      name               = optional(string)
      private_ip_address = string
    })), {})
  }))
  default  = {}
  nullable = false
}

variable "diagnostic_settings" {
  description = <<-EOT
    Diagnostic settings of the vault, keyed by any name that stays stable. The audit log records every access to secrets, keys and certificates:
    - `name`: setting name; defaults to `diag-<key>`.
    - `workspace_resource_id`, `storage_account_resource_id`, `event_hub_authorization_rule_resource_id`, `event_hub_name`, `partner_solution_resource_id`: destinations; set at least one.
    - `log_categories`: log categories such as `AuditEvent`; when empty, `log_groups` is used.
    - `log_groups`: log category groups; defaults to `allLogs`.
    - `metric_categories`: defaults to `AllMetrics`.
    - `log_analytics_destination_type`: `Dedicated` or `AzureDiagnostics`; Key Vault writes to `AzureDiagnostics` either way.
  EOT
  type = map(object({
    name                                     = optional(string)
    workspace_resource_id                    = optional(string)
    storage_account_resource_id              = optional(string)
    event_hub_authorization_rule_resource_id = optional(string)
    event_hub_name                           = optional(string)
    partner_solution_resource_id             = optional(string)
    log_categories                           = optional(set(string), [])
    log_groups                               = optional(set(string), ["allLogs"])
    metric_categories                        = optional(set(string), ["AllMetrics"])
    log_analytics_destination_type           = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for setting in values(var.diagnostic_settings) :
      setting.workspace_resource_id != null || setting.storage_account_resource_id != null || setting.event_hub_authorization_rule_resource_id != null || setting.partner_solution_resource_id != null
    ])
    error_message = "A diagnostic setting needs a workspace, storage account, event hub or partner solution destination."
  }
}

variable "lock" {
  description = <<-EOT
    Management lock on the vault:
    - `kind`: `CanNotDelete` or `ReadOnly`. ReadOnly also blocks changes to secrets, keys and certificates through Terraform.
    - `name`: lock name; defaults to `lock-<kind>`.
    - `notes`: why the lock exists.
  EOT
  type = object({
    kind  = string
    name  = optional(string)
    notes = optional(string)
  })
  default = null

  validation {
    condition     = var.lock == null || contains(["CanNotDelete", "ReadOnly"], try(var.lock.kind, ""))
    error_message = "lock.kind must be CanNotDelete or ReadOnly."
  }
}
