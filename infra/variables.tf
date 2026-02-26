# ============================================================================
# Input Variables — Multi-Tenant AI Gateway Architecture
# ============================================================================

variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "eastus2"
}

variable "base_name" {
  description = "Base name prefix used for naming all resources (must be globally unique)"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,20}$", var.base_name))
    error_message = "base_name must be 3-20 lowercase alphanumeric characters."
  }
}

variable "resource_group_name" {
  description = "Name of the resource group to deploy into"
  type        = string
}

variable "publisher_email" {
  description = "APIM publisher email address"
  type        = string
}

variable "publisher_name" {
  description = "APIM publisher organization name"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default = {
    project     = "multi-tenant-ai-gateway"
    environment = "production"
    managedBy   = "terraform"
  }
}

# --------------------------------------------------------------------------
# Tenant Configuration
# --------------------------------------------------------------------------

variable "tenants" {
  description = "List of tenants to onboard into the AI Gateway"
  type = list(object({
    id                  = string
    display_name        = string
    tokens_per_minute   = number
    requests_per_minute = number
    tier                = string
  }))

  validation {
    condition     = alltrue([for t in var.tenants : contains(["basic", "standard", "premium"], t.tier)])
    error_message = "Each tenant tier must be one of: basic, standard, premium."
  }

  default = [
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
}

# --------------------------------------------------------------------------
# Model Deployment Configuration
# --------------------------------------------------------------------------

variable "model_deployments" {
  description = "Model deployments to create in AI Foundry"
  type = list(object({
    name         = string
    model_name   = string
    model_version = string
    model_format = string
    sku_name     = string
    sku_capacity = number
  }))

  default = [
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
}

# --------------------------------------------------------------------------
# Backend Configuration
# --------------------------------------------------------------------------

variable "secondary_ai_endpoint" {
  description = "Secondary AI Foundry endpoint URL for failover (leave empty to skip)"
  type        = string
  default     = ""
}
