# ============================================================================
# Key Vault Module — secrets management with RBAC
# ============================================================================

variable "location" {
  description = "Azure region for the Key Vault"
  type        = string
}

variable "base_name" {
  description = "Base name prefix for resource naming"
  type        = string
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "apim_principal_id" {
  description = "Principal ID of the APIM managed identity for Key Vault access"
  type        = string
  default     = ""
}

data "azurerm_client_config" "current" {}

# --------------------------------------------------------------------------
# Key Vault — stores tenant subscription keys and sensitive configuration
# --------------------------------------------------------------------------
resource "azurerm_key_vault" "this" {
  name                       = "kv-${var.base_name}"
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  enable_rbac_authorization  = true
  soft_delete_retention_days = 90
  purge_protection_enabled   = true

  network_acls {
    default_action = "Allow"
    bypass         = "AzureServices"
  }

  tags = var.tags
}

# --------------------------------------------------------------------------
# RBAC: Grant APIM managed identity "Key Vault Secrets User" role
# --------------------------------------------------------------------------
resource "azurerm_role_assignment" "apim_key_vault_secrets_user" {
  count = var.apim_principal_id != "" ? 1 : 0

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.apim_principal_id
  principal_type       = "ServicePrincipal"
}

# --------------------------------------------------------------------------
# Outputs
# --------------------------------------------------------------------------
output "key_vault_id" {
  description = "Key Vault resource ID"
  value       = azurerm_key_vault.this.id
}

output "key_vault_name" {
  description = "Key Vault name"
  value       = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "Key Vault URI"
  value       = azurerm_key_vault.this.vault_uri
}
