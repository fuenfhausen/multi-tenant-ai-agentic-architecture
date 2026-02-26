// ============================================================================
// APIM Backend Pool — load balanced AI Foundry backends with failover
// ============================================================================

@description('Name of the existing APIM service')
param apimServiceName string

@description('Primary AI Foundry endpoint URL')
param primaryEndpoint string

@description('Secondary AI Foundry endpoint URL (for failover). Leave empty to skip.')
param secondaryEndpoint string = ''

// --------------------------------------------------------------------------
// Reference existing APIM service
// --------------------------------------------------------------------------
resource apimService 'Microsoft.ApiManagement/service@2024-06-01-preview' existing = {
  name: apimServiceName
}

// --------------------------------------------------------------------------
// Primary backend
// --------------------------------------------------------------------------
resource primaryBackend 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = {
  parent: apimService
  name: 'ai-foundry-primary'
  properties: {
    protocol: 'http'
    url: '${primaryEndpoint}openai'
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
// Secondary backend (if provided)
// --------------------------------------------------------------------------
resource secondaryBackend 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = if (!empty(secondaryEndpoint)) {
  parent: apimService
  name: 'ai-foundry-secondary'
  properties: {
    protocol: 'http'
    url: '${secondaryEndpoint}openai'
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
// Backend Pool — round-robin load balancing across backends
// --------------------------------------------------------------------------
resource backendPool 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = {
  parent: apimService
  name: 'ai-foundry-pool'
  properties: {
    type: 'Pool'
    protocol: 'http'
    url: '${primaryEndpoint}openai'
    pool: {
      services: concat(
        [
          {
            id: primaryBackend.id
            weight: 1
            priority: 1
          }
        ],
        !empty(secondaryEndpoint)
          ? [
              {
                id: secondaryBackend.id
                weight: 1
                priority: 2
              }
            ]
          : []
      )
    }
  }
}

// --------------------------------------------------------------------------
// Outputs
// --------------------------------------------------------------------------
@description('Backend pool ID')
output backendPoolId string = backendPool.id

@description('Backend pool name')
output backendPoolName string = backendPool.name

@description('Primary backend name')
output primaryBackendName string = primaryBackend.name
