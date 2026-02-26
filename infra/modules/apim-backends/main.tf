# ============================================================================
# APIM Backend Pool — load balanced AI Foundry backends with failover
# ============================================================================

variable "apim_service_id" {
  description = "Resource ID of the existing APIM service"
  type        = string
}

variable "primary_endpoint" {
  description = "Primary AI Foundry endpoint URL"
  type        = string
}

variable "secondary_endpoint" {
  description = "Secondary AI Foundry endpoint URL (for failover). Leave empty to skip."
  type        = string
  default     = ""
}

# --------------------------------------------------------------------------
# Primary backend
# --------------------------------------------------------------------------
resource "azapi_resource" "primary_backend" {
  type      = "Microsoft.ApiManagement/service/backends@2024-06-01-preview"
  name      = "ai-foundry-primary"
  parent_id = var.apim_service_id

  body = {
    properties = {
      protocol = "http"
      url      = "${var.primary_endpoint}openai"
      credentials = {
        header = {}
      }
      tls = {
        validateCertificateChain = true
        validateCertificateName  = true
      }
    }
  }
}

# --------------------------------------------------------------------------
# Secondary backend (if provided)
# --------------------------------------------------------------------------
resource "azapi_resource" "secondary_backend" {
  count = var.secondary_endpoint != "" ? 1 : 0

  type      = "Microsoft.ApiManagement/service/backends@2024-06-01-preview"
  name      = "ai-foundry-secondary"
  parent_id = var.apim_service_id

  body = {
    properties = {
      protocol = "http"
      url      = "${var.secondary_endpoint}openai"
      credentials = {
        header = {}
      }
      tls = {
        validateCertificateChain = true
        validateCertificateName  = true
      }
    }
  }
}

# --------------------------------------------------------------------------
# Backend Pool — round-robin load balancing across backends
# --------------------------------------------------------------------------
resource "azapi_resource" "backend_pool" {
  type      = "Microsoft.ApiManagement/service/backends@2024-06-01-preview"
  name      = "ai-foundry-pool"
  parent_id = var.apim_service_id

  body = {
    properties = {
      type     = "Pool"
      protocol = "http"
      url      = "${var.primary_endpoint}openai"
      pool = {
        services = concat(
          [
            {
              id       = azapi_resource.primary_backend.id
              weight   = 1
              priority = 1
            }
          ],
          var.secondary_endpoint != "" ? [
            {
              id       = azapi_resource.secondary_backend[0].id
              weight   = 1
              priority = 2
            }
          ] : []
        )
      }
    }
  }
}

# --------------------------------------------------------------------------
# Outputs
# --------------------------------------------------------------------------
output "backend_pool_id" {
  description = "Backend pool ID"
  value       = azapi_resource.backend_pool.id
}

output "backend_pool_name" {
  description = "Backend pool name"
  value       = azapi_resource.backend_pool.name
}

output "primary_backend_name" {
  description = "Primary backend name"
  value       = azapi_resource.primary_backend.name
}
