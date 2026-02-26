# ============================================================================
# Per-Tenant Product & Subscription — tenant isolation unit in APIM
# ============================================================================

variable "apim_service_id" {
  description = "Resource ID of the existing APIM service"
  type        = string
}

variable "tenant" {
  description = "Tenant configuration"
  type = object({
    id                  = string
    display_name        = string
    tokens_per_minute   = number
    requests_per_minute = number
    tier                = string
  })
}

variable "openai_api_name" {
  description = "Azure OpenAI API name within APIM"
  type        = string
  default     = "azure-openai-api"
}

# --------------------------------------------------------------------------
# Named Value — tenant-specific tokens-per-minute quota
# --------------------------------------------------------------------------
resource "azapi_resource" "tenant_tpm_nv" {
  type      = "Microsoft.ApiManagement/service/namedValues@2024-06-01-preview"
  name      = "tenant-${var.tenant.id}-tpm"
  parent_id = var.apim_service_id

  body = {
    properties = {
      displayName = "tenant-${var.tenant.id}-tpm"
      value       = tostring(var.tenant.tokens_per_minute)
      secret      = false
      tags        = ["tenant", var.tenant.id, "quota"]
    }
  }
}

# --------------------------------------------------------------------------
# Named Value — tenant-specific requests-per-minute quota
# --------------------------------------------------------------------------
resource "azapi_resource" "tenant_rpm_nv" {
  type      = "Microsoft.ApiManagement/service/namedValues@2024-06-01-preview"
  name      = "tenant-${var.tenant.id}-rpm"
  parent_id = var.apim_service_id

  body = {
    properties = {
      displayName = "tenant-${var.tenant.id}-rpm"
      value       = tostring(var.tenant.requests_per_minute)
      secret      = false
      tags        = ["tenant", var.tenant.id, "quota"]
    }
  }
}

# --------------------------------------------------------------------------
# Product — tenant-isolated product with approval requirement
# --------------------------------------------------------------------------
resource "azapi_resource" "tenant_product" {
  type      = "Microsoft.ApiManagement/service/products@2024-06-01-preview"
  name      = "tenant-${var.tenant.id}"
  parent_id = var.apim_service_id

  body = {
    properties = {
      displayName          = "${var.tenant.display_name} - AI Gateway"
      description          = "AI Gateway access for tenant: ${var.tenant.display_name} (${var.tenant.id}). Tier: ${var.tenant.tier}. TPM: ${var.tenant.tokens_per_minute}. RPM: ${var.tenant.requests_per_minute}."
      subscriptionRequired = true
      approvalRequired     = false
      state                = "published"
      terms                = "Usage is monitored and billed per tenant agreement. Token usage is metered."
    }
  }
}

# --------------------------------------------------------------------------
# Product-API association — link the OpenAI API to this tenant's product
# --------------------------------------------------------------------------
resource "azapi_resource" "tenant_product_api" {
  type      = "Microsoft.ApiManagement/service/products/apis@2024-06-01-preview"
  name      = var.openai_api_name
  parent_id = azapi_resource.tenant_product.id

  body = {}
}

# --------------------------------------------------------------------------
# Subscription — tenant's API key for accessing the gateway
# --------------------------------------------------------------------------
resource "azapi_resource" "tenant_subscription" {
  type      = "Microsoft.ApiManagement/service/subscriptions@2024-06-01-preview"
  name      = "sub-tenant-${var.tenant.id}"
  parent_id = var.apim_service_id

  body = {
    properties = {
      displayName  = "${var.tenant.display_name} Subscription"
      scope        = azapi_resource.tenant_product.id
      state        = "active"
      allowTracing = false
    }
  }
}

# --------------------------------------------------------------------------
# Product Policy — tenant-specific rate limiting and isolation
# --------------------------------------------------------------------------
resource "azapi_resource" "tenant_product_policy" {
  type      = "Microsoft.ApiManagement/service/products/policies@2024-06-01-preview"
  name      = "policy"
  parent_id = azapi_resource.tenant_product.id

  body = {
    properties = {
      format = "rawxml"
      value  = templatefile("${path.module}/tenant-policy.xml.tftpl", {
        tenant_id           = var.tenant.id
        tenant_tier         = var.tenant.tier
        requests_per_minute = var.tenant.requests_per_minute
        tokens_per_minute   = var.tenant.tokens_per_minute
      })
    }
  }
}

# --------------------------------------------------------------------------
# Outputs
# --------------------------------------------------------------------------
output "product_id" {
  description = "Product ID for the tenant"
  value       = azapi_resource.tenant_product.id
}

output "subscription_id" {
  description = "Subscription ID for the tenant"
  value       = azapi_resource.tenant_subscription.id
}

output "product_name" {
  description = "Product name"
  value       = azapi_resource.tenant_product.name
}
