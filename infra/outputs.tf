# ============================================================================
# Outputs — Multi-Tenant AI Gateway Architecture
# ============================================================================

output "gateway_url" {
  description = "APIM Gateway URL — tenants connect here"
  value       = module.apim.apim_gateway_url
}

output "apim_name" {
  description = "APIM service name"
  value       = module.apim.apim_name
}

output "ai_foundry_endpoint" {
  description = "AI Foundry endpoint"
  value       = module.ai_foundry.ai_services_endpoint
}

output "app_insights_name" {
  description = "Application Insights name"
  value       = module.monitoring.app_insights_name
}

output "log_analytics_name" {
  description = "Log Analytics workspace name"
  value       = module.monitoring.log_analytics_name
}

output "key_vault_name" {
  description = "Key Vault name"
  value       = module.keyvault.key_vault_name
}

output "tenant_count" {
  description = "Number of tenants onboarded"
  value       = length(var.tenants)
}
