# ============================================================================
# Monitoring Module — Log Analytics + Application Insights
# ============================================================================

variable "location" {
  description = "Azure region for all monitoring resources"
  type        = string
}

variable "base_name" {
  description = "Base name prefix for resource naming"
  type        = string
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# --------------------------------------------------------------------------
# Log Analytics Workspace — stores all diagnostic logs and custom metrics
# --------------------------------------------------------------------------
resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.base_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 90
  daily_quota_gb      = 5

  tags = var.tags
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
}

# --------------------------------------------------------------------------
# Application Insights — collects APIM metrics, token usage, and traces
# --------------------------------------------------------------------------
resource "azurerm_application_insights" "this" {
  name                = "appi-${var.base_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  application_type    = "web"
  workspace_id        = azurerm_log_analytics_workspace.this.id
  retention_in_days   = 90

  tags = var.tags
}

# --------------------------------------------------------------------------
# Outputs
# --------------------------------------------------------------------------
output "app_insights_id" {
  description = "Application Insights resource ID"
  value       = azurerm_application_insights.this.id
}

output "app_insights_instrumentation_key" {
  description = "Application Insights instrumentation key"
  value       = azurerm_application_insights.this.instrumentation_key
  sensitive   = true
}

output "app_insights_connection_string" {
  description = "Application Insights connection string"
  value       = azurerm_application_insights.this.connection_string
  sensitive   = true
}

output "app_insights_name" {
  description = "Application Insights resource name"
  value       = azurerm_application_insights.this.name
}

output "log_analytics_id" {
  description = "Log Analytics workspace ID"
  value       = azurerm_log_analytics_workspace.this.id
}

output "log_analytics_name" {
  description = "Log Analytics workspace name"
  value       = azurerm_log_analytics_workspace.this.name
}

output "log_analytics_workspace_id" {
  description = "Log Analytics workspace customer ID (for queries)"
  value       = azurerm_log_analytics_workspace.this.workspace_id
}
