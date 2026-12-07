output "vault_uri" {
  description = "URI of the vault."
  value       = module.key_vault.vault_uri
}

output "database_password_secret_id" {
  description = "Versionless ID of the database password, for Key Vault references in App Service or Container Apps."
  value       = module.key_vault.secret_ids["database-password"]
}

output "storage_cmk_key_id" {
  description = "Versionless ID of the key, for customer-managed keys that follow its rotation."
  value       = module.key_vault.key_ids["storage-cmk"]
}

output "private_endpoint_ip_address" {
  description = "Private IP address of the vault in the virtual network."
  value       = module.key_vault.private_endpoints["primary"].private_ip_address
}
