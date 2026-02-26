# ============================================================================
# Azure API Management — Multi-Tenant AI Gateway
#
# NOTE: Uses azapi_resource for APIM service because Basicv2 SKU requires
# the 2024-06-01-preview API version not yet GA in azurerm.
# Child resources use azapi_resource for consistency with the preview API.
# ============================================================================

variable "location" {
  description = "Azure region for APIM"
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

variable "publisher_email" {
  description = "APIM publisher email address"
  type        = string
}

variable "publisher_name" {
  description = "APIM publisher organization name"
  type        = string
}

variable "app_insights_id" {
  description = "Application Insights resource ID for APIM diagnostics"
  type        = string
}

variable "app_insights_instrumentation_key" {
  description = "Application Insights instrumentation key"
  type        = string
  sensitive   = true
}

variable "ai_services_endpoint" {
  description = "AI Services endpoint for backend configuration"
  type        = string
}

variable "embeddings_deployment_name" {
  description = "Embeddings backend deployment name for semantic caching"
  type        = string
  default     = "text-embedding-3-large"
}

# --------------------------------------------------------------------------
# API Management Service — Basicv2 SKU (preview API version required)
# --------------------------------------------------------------------------
resource "azapi_resource" "apim_service" {
  type      = "Microsoft.ApiManagement/service@2024-06-01-preview"
  name      = "apim-${var.base_name}"
  location  = var.location
  parent_id = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/resourceGroups/${var.resource_group_name}"

  identity {
    type = "SystemAssigned"
  }

  body = {
    sku = {
      name     = "Basicv2"
      capacity = 1
    }
    properties = {
      publisherEmail = var.publisher_email
      publisherName  = var.publisher_name
    }
  }

  tags = var.tags

  # APIM provisioning can take 30+ minutes
  timeouts {
    create = "90m"
    update = "60m"
    delete = "60m"
  }

  response_export_values = [
    "properties.gatewayUrl",
    "identity.principalId"
  ]
}

data "azurerm_client_config" "current" {}

# --------------------------------------------------------------------------
# Application Insights Logger — for token metrics and diagnostics
# --------------------------------------------------------------------------
resource "azapi_resource" "apim_logger" {
  type      = "Microsoft.ApiManagement/service/loggers@2024-06-01-preview"
  name      = "appinsights-logger"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      loggerType = "applicationInsights"
      resourceId = var.app_insights_id
      credentials = {
        instrumentationKey = var.app_insights_instrumentation_key
      }
    }
  }
}

# --------------------------------------------------------------------------
# Diagnostic settings — log all API requests to Application Insights
# --------------------------------------------------------------------------
resource "azapi_resource" "apim_diagnostics" {
  type      = "Microsoft.ApiManagement/service/diagnostics@2024-06-01-preview"
  name      = "applicationinsights"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      loggerId                = azapi_resource.apim_logger.id
      alwaysLog               = "allErrors"
      logClientIp             = true
      httpCorrelationProtocol = "W3C"
      verbosity               = "information"
      sampling = {
        percentage   = 100
        samplingType = "fixed"
      }
      frontend = {
        request = {
          headers = ["X-Tenant-Id"]
          body    = { bytes = 0 }
        }
        response = {
          headers = []
          body    = { bytes = 0 }
        }
      }
      backend = {
        request = {
          headers = []
          body    = { bytes = 0 }
        }
        response = {
          headers = []
          body    = { bytes = 0 }
        }
      }
    }
  }
}

# --------------------------------------------------------------------------
# Named Values — gateway-level configuration
# --------------------------------------------------------------------------
resource "azapi_resource" "nv_content_safety_threshold" {
  type      = "Microsoft.ApiManagement/service/namedValues@2024-06-01-preview"
  name      = "content-safety-threshold"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      displayName = "content-safety-threshold"
      value       = "4"
      secret      = false
      tags        = ["global", "content-safety"]
    }
  }
}

resource "azapi_resource" "nv_cache_score_threshold" {
  type      = "Microsoft.ApiManagement/service/namedValues@2024-06-01-preview"
  name      = "cache-score-threshold"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      displayName = "cache-score-threshold"
      value       = "0.8"
      secret      = false
      tags        = ["global", "caching"]
    }
  }
}

resource "azapi_resource" "nv_cache_duration" {
  type      = "Microsoft.ApiManagement/service/namedValues@2024-06-01-preview"
  name      = "cache-duration-seconds"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      displayName = "cache-duration-seconds"
      value       = "120"
      secret      = false
      tags        = ["global", "caching"]
    }
  }
}

# --------------------------------------------------------------------------
# Backend — AI Foundry primary endpoint
# --------------------------------------------------------------------------
resource "azapi_resource" "backend_ai_foundry" {
  type      = "Microsoft.ApiManagement/service/backends@2024-06-01-preview"
  name      = "ai-foundry-backend"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      protocol = "http"
      url      = "${var.ai_services_endpoint}openai"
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
# Backend — Embeddings endpoint (for semantic caching)
# --------------------------------------------------------------------------
resource "azapi_resource" "backend_embeddings" {
  type      = "Microsoft.ApiManagement/service/backends@2024-06-01-preview"
  name      = "embeddings-backend"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      protocol = "http"
      url      = "${var.ai_services_endpoint}openai/deployments/${var.embeddings_deployment_name}"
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
# API — Azure OpenAI proxy (all tenants share this API, isolated by product)
# --------------------------------------------------------------------------
resource "azapi_resource" "openai_api" {
  type      = "Microsoft.ApiManagement/service/apis@2024-06-01-preview"
  name      = "azure-openai-api"
  parent_id = azapi_resource.apim_service.id

  body = {
    properties = {
      displayName = "Azure OpenAI API"
      description = "Multi-tenant AI Gateway proxying Azure OpenAI via Microsoft Foundry"
      path        = "openai"
      protocols   = ["https"]
      subscriptionRequired = true
      subscriptionKeyParameterNames = {
        header = "api-key"
        query  = "api-key"
      }
      serviceUrl = "${var.ai_services_endpoint}openai"
      apiType    = "http"
    }
  }
}

# --------------------------------------------------------------------------
# Chat Completions operation
# --------------------------------------------------------------------------
resource "azapi_resource" "chat_completions_op" {
  type      = "Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview"
  name      = "chat-completions"
  parent_id = azapi_resource.openai_api.id

  body = {
    properties = {
      displayName = "Chat Completions"
      method      = "POST"
      urlTemplate = "/deployments/{deployment-id}/chat/completions"
      templateParameters = [
        {
          name        = "deployment-id"
          required    = true
          type        = "string"
          description = "The deployment name of the model"
        }
      ]
      request = {
        queryParameters = [
          {
            name        = "api-version"
            required    = true
            type        = "string"
            description = "API version"
          }
        ]
      }
    }
  }
}

# --------------------------------------------------------------------------
# Completions operation
# --------------------------------------------------------------------------
resource "azapi_resource" "completions_op" {
  type      = "Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview"
  name      = "completions"
  parent_id = azapi_resource.openai_api.id

  body = {
    properties = {
      displayName = "Completions"
      method      = "POST"
      urlTemplate = "/deployments/{deployment-id}/completions"
      templateParameters = [
        {
          name        = "deployment-id"
          required    = true
          type        = "string"
          description = "The deployment name of the model"
        }
      ]
      request = {
        queryParameters = [
          {
            name        = "api-version"
            required    = true
            type        = "string"
            description = "API version"
          }
        ]
      }
    }
  }
}

# --------------------------------------------------------------------------
# Embeddings operation
# --------------------------------------------------------------------------
resource "azapi_resource" "embeddings_op" {
  type      = "Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview"
  name      = "embeddings"
  parent_id = azapi_resource.openai_api.id

  body = {
    properties = {
      displayName = "Embeddings"
      method      = "POST"
      urlTemplate = "/deployments/{deployment-id}/embeddings"
      templateParameters = [
        {
          name        = "deployment-id"
          required    = true
          type        = "string"
          description = "The deployment name of the model"
        }
      ]
      request = {
        queryParameters = [
          {
            name        = "api-version"
            required    = true
            type        = "string"
            description = "API version"
          }
        ]
      }
    }
  }
}

# --------------------------------------------------------------------------
# API Policy — main multi-tenant policy combining all patterns
# --------------------------------------------------------------------------
resource "azapi_resource" "openai_api_policy" {
  type      = "Microsoft.ApiManagement/service/apis/policies@2024-06-01-preview"
  name      = "policy"
  parent_id = azapi_resource.openai_api.id

  body = {
    properties = {
      format = "rawxml"
      value  = file("${path.root}/../policies/api-policy.xml")
    }
  }
}

# --------------------------------------------------------------------------
# Outputs
# --------------------------------------------------------------------------
output "apim_id" {
  description = "APIM resource ID"
  value       = azapi_resource.apim_service.id
}

output "apim_name" {
  description = "APIM service name"
  value       = azapi_resource.apim_service.name
}

output "apim_gateway_url" {
  description = "APIM gateway URL"
  value       = azapi_resource.apim_service.output.properties.gatewayUrl
}

output "apim_principal_id" {
  description = "APIM managed identity principal ID"
  value       = azapi_resource.apim_service.output.identity.principalId
}

output "openai_api_id" {
  description = "Azure OpenAI API ID within APIM"
  value       = azapi_resource.openai_api.id
}
