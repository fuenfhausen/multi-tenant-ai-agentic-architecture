# ============================================================================
# Main Orchestrator — Multi-Tenant AI Gateway Architecture (Terraform)
#
# Deploys:
#   1. Resource Group
#   2. Log Analytics + Application Insights (observability)
#   3. Azure Key Vault (secrets management)
#   4. Microsoft Foundry / AI Services (AI model backends)
#   5. Azure API Management (AI Gateway with tenant isolation)
#   6. Backend pool configuration (load balancing)
#   7. Per-tenant products & subscriptions
# ============================================================================

# --------------------------------------------------------------------------
# Data Sources
# --------------------------------------------------------------------------
data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

# --------------------------------------------------------------------------
# Module 1: Monitoring (Log Analytics + Application Insights)
# --------------------------------------------------------------------------
module "monitoring" {
  source = "./modules/monitoring"

  location            = var.location
  base_name           = var.base_name
  resource_group_name = data.azurerm_resource_group.this.name
  tags                = var.tags
}

# --------------------------------------------------------------------------
# Module 2: Microsoft Foundry (AI Services + Model Deployments)
# Deploy early so its endpoint is available for APIM backend config
# --------------------------------------------------------------------------
module "ai_foundry" {
  source = "./modules/ai-foundry"

  location            = var.location
  base_name           = var.base_name
  resource_group_name = data.azurerm_resource_group.this.name
  tags                = var.tags
  model_deployments   = var.model_deployments
  apim_principal_id   = module.apim.apim_principal_id
}

# --------------------------------------------------------------------------
# Module 3: API Management (AI Gateway)
# --------------------------------------------------------------------------
module "apim" {
  source = "./modules/apim"

  location                         = var.location
  base_name                        = var.base_name
  resource_group_name              = data.azurerm_resource_group.this.name
  tags                             = var.tags
  publisher_email                  = var.publisher_email
  publisher_name                   = var.publisher_name
  app_insights_id                  = module.monitoring.app_insights_id
  app_insights_instrumentation_key = module.monitoring.app_insights_instrumentation_key
  ai_services_endpoint             = module.ai_foundry.ai_services_endpoint
}

# --------------------------------------------------------------------------
# Module 4: Key Vault (secrets management)
# --------------------------------------------------------------------------
module "keyvault" {
  source = "./modules/keyvault"

  location            = var.location
  base_name           = var.base_name
  resource_group_name = data.azurerm_resource_group.this.name
  tags                = var.tags
  apim_principal_id   = module.apim.apim_principal_id
}

# --------------------------------------------------------------------------
# Module 5: Backend Pool (load balancing)
# --------------------------------------------------------------------------
module "backends" {
  source = "./modules/apim-backends"

  apim_service_id    = module.apim.apim_id
  primary_endpoint   = module.ai_foundry.ai_services_endpoint
  secondary_endpoint = var.secondary_ai_endpoint
}

# --------------------------------------------------------------------------
# Module 6: Tenant Products & Subscriptions (one per tenant)
# --------------------------------------------------------------------------
module "tenant_products" {
  source   = "./modules/tenant-product"
  for_each = { for t in var.tenants : t.id => t }

  apim_service_id = module.apim.apim_id
  tenant          = each.value
}
