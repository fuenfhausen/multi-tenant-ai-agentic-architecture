# ============================================================================
# Microsoft Foundry (Azure AI Services) — AI model backends
# ============================================================================

variable "location" {
  description = "Azure region for the AI Foundry resource"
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

variable "model_deployments" {
  description = "Model deployments to create"
  type = list(object({
    name         = string
    model_name   = string
    model_version = string
    model_format = string
    sku_name     = string
    sku_capacity = number
  }))
}

variable "apim_principal_id" {
  description = "Principal ID of the APIM managed identity to grant Cognitive Services User role"
  type        = string
  default     = ""
}

# --------------------------------------------------------------------------
# AI Services resource (Microsoft Foundry / kind: AIServices)
# --------------------------------------------------------------------------
resource "azurerm_cognitive_account" "this" {
  name                  = "ai-${var.base_name}"
  location              = var.location
  resource_group_name   = var.resource_group_name
  kind                  = "AIServices"
  sku_name              = "S0"
  custom_subdomain_name = "ai-${var.base_name}"

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# --------------------------------------------------------------------------
# Model deployments
# --------------------------------------------------------------------------
resource "azurerm_cognitive_deployment" "this" {
  for_each = { for d in var.model_deployments : d.name => d }

  name                 = each.value.name
  cognitive_account_id = azurerm_cognitive_account.this.id

  model {
    format  = each.value.model_format
    name    = each.value.model_name
    version = each.value.model_version
  }

  sku {
    name     = each.value.sku_name
    capacity = each.value.sku_capacity
  }

  # Deploy models sequentially to avoid conflicts
  depends_on = [azurerm_cognitive_account.this]
}

# --------------------------------------------------------------------------
# RBAC: Grant APIM managed identity "Cognitive Services User" role
# --------------------------------------------------------------------------
resource "azurerm_role_assignment" "apim_cognitive_services_user" {
  count = var.apim_principal_id != "" ? 1 : 0

  scope                = azurerm_cognitive_account.this.id
  role_definition_name = "Cognitive Services User"
  principal_id         = var.apim_principal_id
  principal_type       = "ServicePrincipal"
}

# --------------------------------------------------------------------------
# Outputs
# --------------------------------------------------------------------------
output "ai_services_id" {
  description = "AI Services resource ID"
  value       = azurerm_cognitive_account.this.id
}

output "ai_services_name" {
  description = "AI Services resource name"
  value       = azurerm_cognitive_account.this.name
}

output "ai_services_endpoint" {
  description = "AI Foundry endpoint URL"
  value       = azurerm_cognitive_account.this.endpoint
}

output "ai_model_inference_endpoint" {
  description = "AI Model Inference endpoint"
  value       = "${azurerm_cognitive_account.this.endpoint}openai/"
}

output "ai_services_principal_id" {
  description = "AI Services principal ID"
  value       = azurerm_cognitive_account.this.identity[0].principal_id
}
