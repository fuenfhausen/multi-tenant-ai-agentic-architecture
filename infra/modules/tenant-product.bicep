// ============================================================================
// Per-Tenant Product & Subscription — tenant isolation unit in APIM
// ============================================================================

import { tenantConfig } from '../types.bicep'

@description('Name of the existing APIM service')
param apimServiceName string

@description('Tenant configuration')
param tenant tenantConfig

@description('Azure OpenAI API name within APIM')
param openaiApiName string = 'azure-openai-api'

// --------------------------------------------------------------------------
// Reference existing APIM service
// --------------------------------------------------------------------------
resource apimService 'Microsoft.ApiManagement/service@2024-06-01-preview' existing = {
  name: apimServiceName
}

// --------------------------------------------------------------------------
// Named Value — tenant-specific tokens-per-minute quota
// --------------------------------------------------------------------------
resource tenantTpmNamedValue 'Microsoft.ApiManagement/service/namedValues@2024-06-01-preview' = {
  parent: apimService
  name: 'tenant-${tenant.id}-tpm'
  properties: {
    displayName: 'tenant-${tenant.id}-tpm'
    value: string(tenant.tokensPerMinute)
    secret: false
    tags: ['tenant', tenant.id, 'quota']
  }
}

// --------------------------------------------------------------------------
// Named Value — tenant-specific requests-per-minute quota
// --------------------------------------------------------------------------
resource tenantRpmNamedValue 'Microsoft.ApiManagement/service/namedValues@2024-06-01-preview' = {
  parent: apimService
  name: 'tenant-${tenant.id}-rpm'
  properties: {
    displayName: 'tenant-${tenant.id}-rpm'
    value: string(tenant.requestsPerMinute)
    secret: false
    tags: ['tenant', tenant.id, 'quota']
  }
}

// --------------------------------------------------------------------------
// Product — tenant-isolated product with approval requirement
// --------------------------------------------------------------------------
resource tenantProduct 'Microsoft.ApiManagement/service/products@2024-06-01-preview' = {
  parent: apimService
  name: 'tenant-${tenant.id}'
  properties: {
    displayName: '${tenant.displayName} - AI Gateway'
    description: 'AI Gateway access for tenant: ${tenant.displayName} (${tenant.id}). Tier: ${tenant.tier}. TPM: ${tenant.tokensPerMinute}. RPM: ${tenant.requestsPerMinute}.'
    subscriptionRequired: true
    approvalRequired: false
    state: 'published'
    terms: 'Usage is monitored and billed per tenant agreement. Token usage is metered.'
  }
}

// --------------------------------------------------------------------------
// Product-API association — link the OpenAI API to this tenant's product
// --------------------------------------------------------------------------
resource tenantProductApi 'Microsoft.ApiManagement/service/products/apis@2024-06-01-preview' = {
  parent: tenantProduct
  name: openaiApiName
}

// --------------------------------------------------------------------------
// Subscription — tenant's API key for accessing the gateway
// --------------------------------------------------------------------------
resource tenantSubscription 'Microsoft.ApiManagement/service/subscriptions@2024-06-01-preview' = {
  parent: apimService
  name: 'sub-tenant-${tenant.id}'
  properties: {
    displayName: '${tenant.displayName} Subscription'
    scope: tenantProduct.id
    state: 'active'
    allowTracing: false
  }
}

// --------------------------------------------------------------------------
// Product Policy — tenant-specific rate limiting and isolation
// --------------------------------------------------------------------------
resource tenantProductPolicy 'Microsoft.ApiManagement/service/products/policies@2024-06-01-preview' = {
  parent: tenantProduct
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: '''
<policies>
    <inbound>
        <base />
        <!-- Inject tenant context for downstream policies and logging -->
        <set-header name="X-Tenant-Id" exists-action="override">
            <value>${tenant.id}</value>
        </set-header>
        <set-variable name="tenantId" value="${tenant.id}" />
        <set-variable name="tenantTier" value="${tenant.tier}" />
        <!-- Per-tenant request rate limiting -->
        <rate-limit-by-key
            calls="${tenant.requestsPerMinute}"
            renewal-period="60"
            counter-key="${tenant.id}"
            remaining-calls-variable-name="remainingCalls" />
        <!-- Per-tenant token rate limiting -->
        <azure-openai-token-limit
            counter-key="${tenant.id}"
            tokens-per-minute="${tenant.tokensPerMinute}"
            estimate-prompt-tokens="true"
            remaining-tokens-variable-name="remainingTokens" />
    </inbound>
    <backend>
        <base />
    </backend>
    <outbound>
        <!-- Return rate limit headers so tenants can self-monitor -->
        <set-header name="X-Rate-Limit-Remaining-Requests" exists-action="override">
            <value>@(context.Variables.GetValueOrDefault<int>("remainingCalls", 0).ToString())</value>
        </set-header>
        <set-header name="X-Rate-Limit-Remaining-Tokens" exists-action="override">
            <value>@(context.Variables.GetValueOrDefault<int>("remainingTokens", 0).ToString())</value>
        </set-header>
        <base />
    </outbound>
    <on-error>
        <base />
    </on-error>
</policies>
'''
  }
}

// --------------------------------------------------------------------------
// Outputs
// --------------------------------------------------------------------------
@description('Product ID for the tenant')
output productId string = tenantProduct.id

@description('Subscription ID for the tenant')
output subscriptionId string = tenantSubscription.id

@description('Product name')
output productName string = tenantProduct.name
