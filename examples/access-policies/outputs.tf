output "vault_uri" {
  description = "URI of the vault."
  value       = module.key_vault.vault_uri
}

output "access_policy_ids" {
  description = "IDs of the access policies."
  value       = module.key_vault.access_policy_ids
}
