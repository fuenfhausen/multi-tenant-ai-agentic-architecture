// ============================================================================
// Azure API Management — Multi-Tenant AI Gateway
// ============================================================================

@description('Azure region for APIM')
param location string

@description('Base name prefix for resource naming')
param baseName string

@description('Tags to apply to all resources')
param tags object = {}

@description('APIM publisher email address')
param publisherEmail string

@description('APIM publisher organization name')
param publisherName string

@description('Application Insights resource ID for APIM diagnostics')
param appInsightsId string

@description('Application Insights instrumentation key')
param appInsightsInstrumentationKey string

@description('AI Services endpoint for backend configuration')
param aiServicesEndpoint string

@description('Embeddings backend deployment name for semantic caching')
param embeddingsDeploymentName string = 'text-embedding-3-large'

// --------------------------------------------------------------------------
// API Management Service — Basicv2 SKU for cost/speed optimization
// --------------------------------------------------------------------------

// NOTE: Using 2024-06-01-preview because Basicv2 SKU support currently requires this preview API version.
resource apimService 'Microsoft.ApiManagement/service@2024-06-01-preview' = {
  name: 'apim-${baseName}'
  location: location
  tags: tags
  sku: {
    name: 'Basicv2'
    capacity: 1
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publisherEmail: publisherEmail
    publisherName: publisherName
  }
}

// --------------------------------------------------------------------------
// Application Insights Logger — for token metrics and diagnostics
// --------------------------------------------------------------------------
resource apimLogger 'Microsoft.ApiManagement/service/loggers@2024-06-01-preview' = {
  parent: apimService
  name: 'appinsights-logger'
  properties: {
    loggerType: 'applicationInsights'
    resourceId: appInsightsId
    credentials: {
      instrumentationKey: appInsightsInstrumentationKey
    }
  }
}

// --------------------------------------------------------------------------
// Diagnostic settings — log all API requests to Application Insights
// --------------------------------------------------------------------------
resource apimDiagnostics 'Microsoft.ApiManagement/service/diagnostics@2024-06-01-preview' = {
  parent: apimService
  name: 'applicationinsights'
  properties: {
    loggerId: apimLogger.id
    alwaysLog: 'allErrors'
    logClientIp: true
    httpCorrelationProtocol: 'W3C'
    verbosity: 'information'
    sampling: {
      percentage: 100
      samplingType: 'fixed'
    }
    frontend: {
      request: {
        headers: ['X-Tenant-Id']
        body: { bytes: 0 }
      }
      response: {
        headers: []
        body: { bytes: 0 }
      }
    }
    backend: {
      request: {
        headers: []
        body: { bytes: 0 }
      }
      response: {
        headers: []
        body: { bytes: 0 }
      }
    }
  }
}

// --------------------------------------------------------------------------
// Named Values — gateway-level configuration
// --------------------------------------------------------------------------
resource namedValueContentSafetyThreshold 'Microsoft.ApiManagement/service/namedValues@2024-06-01-preview' = {
  parent: apimService
  name: 'content-safety-threshold'
  properties: {
    displayName: 'content-safety-threshold'
    value: '4'
    secret: false
    tags: ['global', 'content-safety']
  }
}

resource namedValueCacheScoreThreshold 'Microsoft.ApiManagement/service/namedValues@2024-06-01-preview' = {
  parent: apimService
  name: 'cache-score-threshold'
  properties: {
    displayName: 'cache-score-threshold'
    value: '0.8'
    secret: false
    tags: ['global', 'caching']
  }
}

resource namedValueCacheDuration 'Microsoft.ApiManagement/service/namedValues@2024-06-01-preview' = {
  parent: apimService
  name: 'cache-duration-seconds'
  properties: {
    displayName: 'cache-duration-seconds'
    value: '120'
    secret: false
    tags: ['global', 'caching']
  }
}

// --------------------------------------------------------------------------
// Backend — AI Foundry primary endpoint
// --------------------------------------------------------------------------
resource backendAiFoundry 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = {
  parent: apimService
  name: 'ai-foundry-backend'
  properties: {
    protocol: 'http'
    url: '${aiServicesEndpoint}openai'
    credentials: {
      header: {}
    }
    tls: {
      validateCertificateChain: true
      validateCertificateName: true
    }
  }
}

// --------------------------------------------------------------------------
// Backend — Embeddings endpoint (for semantic caching)
// --------------------------------------------------------------------------
resource backendEmbeddings 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = {
  parent: apimService
  name: 'embeddings-backend'
  properties: {
    protocol: 'http'
    url: '${aiServicesEndpoint}openai/deployments/${embeddingsDeploymentName}'
    credentials: {
      header: {}
    }
    tls: {
      validateCertificateChain: true
      validateCertificateName: true
    }
  }
}

// --------------------------------------------------------------------------
// API — Azure OpenAI proxy (all tenants share this API, isolated by product)
// --------------------------------------------------------------------------
resource openaiApi 'Microsoft.ApiManagement/service/apis@2024-06-01-preview' = {
  parent: apimService
  name: 'azure-openai-api'
  properties: {
    displayName: 'Azure OpenAI API'
    description: 'Multi-tenant AI Gateway proxying Azure OpenAI via Microsoft Foundry'
    path: 'openai'
    protocols: ['https']
    subscriptionRequired: true
    subscriptionKeyParameterNames: {
      header: 'api-key'
      query: 'api-key'
    }
    serviceUrl: '${aiServicesEndpoint}openai'
    apiType: 'http'
  }
}

// Chat Completions operation
resource chatCompletionsOp 'Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview' = {
  parent: openaiApi
  name: 'chat-completions'
  properties: {
    displayName: 'Chat Completions'
    method: 'POST'
    urlTemplate: '/deployments/{deployment-id}/chat/completions'
    templateParameters: [
      {
        name: 'deployment-id'
        required: true
        type: 'string'
        description: 'The deployment name of the model'
      }
    ]
    request: {
      queryParameters: [
        {
          name: 'api-version'
          required: true
          type: 'string'
          description: 'API version'
        }
      ]
    }
  }
}

// Completions operation
resource completionsOp 'Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview' = {
  parent: openaiApi
  name: 'completions'
  properties: {
    displayName: 'Completions'
    method: 'POST'
    urlTemplate: '/deployments/{deployment-id}/completions'
    templateParameters: [
      {
        name: 'deployment-id'
        required: true
        type: 'string'
        description: 'The deployment name of the model'
      }
    ]
    request: {
      queryParameters: [
        {
          name: 'api-version'
          required: true
          type: 'string'
          description: 'API version'
        }
      ]
    }
  }
}

// Embeddings operation
resource embeddingsOp 'Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview' = {
  parent: openaiApi
  name: 'embeddings'
  properties: {
    displayName: 'Embeddings'
    method: 'POST'
    urlTemplate: '/deployments/{deployment-id}/embeddings'
    templateParameters: [
      {
        name: 'deployment-id'
        required: true
        type: 'string'
        description: 'The deployment name of the model'
      }
    ]
    request: {
      queryParameters: [
        {
          name: 'api-version'
          required: true
          type: 'string'
          description: 'API version'
        }
      ]
    }
  }
}

// --------------------------------------------------------------------------
// API Policy — main multi-tenant policy combining all patterns
// --------------------------------------------------------------------------
resource openaiApiPolicy 'Microsoft.ApiManagement/service/apis/policies@2024-06-01-preview' = {
  parent: openaiApi
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: loadTextContent('../../policies/api-policy.xml')
  }
}

// --------------------------------------------------------------------------
// Outputs
// --------------------------------------------------------------------------
@description('APIM resource ID')
output apimId string = apimService.id

@description('APIM service name')
output apimName string = apimService.name

@description('APIM gateway URL')
output apimGatewayUrl string = apimService.properties.gatewayUrl

@description('APIM managed identity principal ID')
output apimPrincipalId string = apimService.identity.principalId

@description('Azure OpenAI API ID within APIM')
output openaiApiId string = openaiApi.id
