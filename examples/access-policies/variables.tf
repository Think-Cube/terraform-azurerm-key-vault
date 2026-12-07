variable "location" {
  description = "Azure region of the example resources."
  type        = string
  default     = "westeurope"
}

variable "name" {
  description = "Globally unique name of the vault."
  type        = string
  default     = "kv-legacy-weu"
}

variable "allowed_ip_ranges" {
  description = "Public IP addresses or CIDR ranges allowed to reach the vault."
  type        = set(string)
  default     = ["203.0.113.0/24"]
}

variable "app_readers_group_object_id" {
  description = "Object ID of the Entra ID group whose members may read secrets."
  type        = string
  default     = "00000000-0000-0000-0000-000000000000"
}
