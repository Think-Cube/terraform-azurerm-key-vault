variable "location" {
  description = "Azure region of the example resources."
  type        = string
  default     = "westeurope"
}

variable "name" {
  description = "Globally unique name of the vault."
  type        = string
  default     = "kv-app-prod-weu"
}
