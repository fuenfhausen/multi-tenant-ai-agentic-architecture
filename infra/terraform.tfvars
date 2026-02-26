# ============================================================================
# Parameter Values for Multi-Tenant AI Gateway deployment
# ============================================================================

base_name       = "mtaigateway"
publisher_email = "admin@contoso.com"
publisher_name  = "Contoso AI Platform"
location        = "eastus2"

resource_group_name = "rg-mtaigateway"

tags = {
  project     = "multi-tenant-ai-gateway"
  environment = "production"
  managedBy   = "terraform"
}

# ---------------------------------------------------------------------------
# Tenants — add/remove tenants here to onboard/offboard
# ---------------------------------------------------------------------------
tenants = [
  {
    id                  = "contoso"
    display_name        = "Contoso Corp"
    tokens_per_minute   = 10000
    requests_per_minute = 100
    tier                = "standard"
  },
  {
    id                  = "fabrikam"
    display_name        = "Fabrikam Inc"
    tokens_per_minute   = 50000
    requests_per_minute = 500
    tier                = "premium"
  },
  {
    id                  = "adventureworks"
    display_name        = "Adventure Works"
    tokens_per_minute   = 5000
    requests_per_minute = 50
    tier                = "basic"
  }
]

# ---------------------------------------------------------------------------
# Model Deployments
# ---------------------------------------------------------------------------
model_deployments = [
  {
    name         = "gpt-4o"
    model_name   = "gpt-4o"
    model_version = "2024-11-20"
    model_format = "OpenAI"
    sku_name     = "GlobalStandard"
    sku_capacity = 30
  },
  {
    name         = "gpt-4o-mini"
    model_name   = "gpt-4o-mini"
    model_version = "2024-07-18"
    model_format = "OpenAI"
    sku_name     = "GlobalStandard"
    sku_capacity = 50
  },
  {
    name         = "text-embedding-3-large"
    model_name   = "text-embedding-3-large"
    model_version = "1"
    model_format = "OpenAI"
    sku_name     = "Standard"
    sku_capacity = 50
  }
]
