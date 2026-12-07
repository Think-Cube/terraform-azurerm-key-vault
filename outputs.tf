output "id" {
  description = "Resource ID of the vault, for role assignments and diagnostic settings."
  value       = azurerm_key_vault.this.id
}

output "name" {
  description = "Name of the vault."
  value       = azurerm_key_vault.this.name
}

output "vault_uri" {
  description = "URI of the vault, such as `https://kv-app.vault.azure.net/`, for applications and SDKs."
  value       = azurerm_key_vault.this.vault_uri
}

output "resource" {
  description = "The whole `azurerm_key_vault` resource, for attributes without a dedicated output."
  value       = azurerm_key_vault.this
}

output "secret_ids" {
  description = "Versionless IDs of the secrets, by the keys of `secrets`, for Key Vault references that follow the latest version."
  value       = { for key, secret in azurerm_key_vault_secret.this : key => secret.versionless_id }
}

output "key_ids" {
  description = "Versionless IDs of the keys, by the keys of `keys`, for customer-managed keys that rotate automatically."
  value       = { for key, vault_key in azurerm_key_vault_key.this : key => vault_key.versionless_id }
}

output "certificate_ids" {
  description = "Versionless IDs of the certificates, by the keys of `certificates`."
  value       = { for key, certificate in azurerm_key_vault_certificate.this : key => certificate.versionless_id }
}

output "certificate_secret_ids" {
  description = "Versionless secret IDs of the certificates, by the keys of `certificates`, for App Service, Application Gateway and Front Door."
  value       = { for key, certificate in azurerm_key_vault_certificate.this : key => certificate.versionless_secret_id }
}

output "private_endpoints" {
  description = "Private endpoints by the keys of `private_endpoints`: `id` and the `private_ip_address` of the connection."
  value = {
    for key, endpoint in azurerm_private_endpoint.this : key => {
      id                 = endpoint.id
      private_ip_address = endpoint.private_service_connection[0].private_ip_address
    }
  }
}

output "certificate_issuer_ids" {
  description = "IDs of the certificate issuers, by the keys of `certificate_issuers`."
  value       = { for key, issuer in azurerm_key_vault_certificate_issuer.this : key => issuer.id }
}

output "access_policy_ids" {
  description = "IDs of the access policies, by the keys of `access_policies`."
  value       = { for key, policy in azurerm_key_vault_access_policy.this : key => policy.id }
}

output "role_assignment_ids" {
  description = "IDs of the role assignments, by the keys of `role_assignments`."
  value       = { for key, assignment in azurerm_role_assignment.this : key => assignment.id }
}
