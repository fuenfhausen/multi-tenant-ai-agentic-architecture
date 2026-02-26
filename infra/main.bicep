// ============================================================================
// Main Orchestrator — Multi-Tenant AI Gateway Architecture
//
// Deploys:
//   1. Log Analytics + Application Insights (observability)
//   2. Azure Key Vault (secrets management)
//   3. Microsoft Foundry / AI Services (AI model backends)
//   4. Azure API Management (AI Gateway with tenant isolation)
//   5. Backend pool configuration (load balancing)
//   6. Per-tenant products & subscriptions
// ============================================================================

import { tenantConfig, modelDeploymentConfig } from './types.bicep'

targetScope = 'resourceGroup'

// --------------------------------------------------------------------------
// Parameters
// --------------------------------------------------------------------------

@description('Azure region for all resources')
param location string = resourceGroup().location

@description('Base name prefix used for naming all resources (must be globally unique)')
param baseName string

@description('APIM publisher email address')
param publisherEmail string

@description('APIM publisher organization name')
param publisherName string

@description('Tags applied to all resources')
param tags object = {
  project: 'multi-tenant-ai-gateway'
  environment: 'production'
  managedBy: 'bicep'
}

@description('List of tenants to onboard into the AI Gateway')
param tenants tenantConfig[] = [
  {
    id: 'contoso'
    displayName: 'Contoso Corp'
    tokensPerMinute: 10000
    requestsPerMinute: 100
    tier: 'standard'
  }
  {
    id: 'fabrikam'
    displayName: 'Fabrikam Inc'
    tokensPerMinute: 50000
    requestsPerMinute: 500
    tier: 'premium'
  }
  {
    id: 'adventureworks'
    displayName: 'Adventure Works'
    tokensPerMinute: 5000
    requestsPerMinute: 50
    tier: 'basic'
  }
]

@description('Model deployments to create in AI Foundry')
param modelDeployments modelDeploymentConfig[] = [
  {
    name: 'gpt-4o'
    modelName: 'gpt-4o'
    modelVersion: '2024-11-20'
    modelFormat: 'OpenAI'
    skuName: 'GlobalStandard'
    skuCapacity: 30
  }
  {
    name: 'gpt-4o-mini'
    modelName: 'gpt-4o-mini'
    modelVersion: '2024-07-18'
    modelFormat: 'OpenAI'
    skuName: 'GlobalStandard'
    skuCapacity: 50
  }
  {
    name: 'text-embedding-3-large'
    modelName: 'text-embedding-3-large'
    modelVersion: '1'
    modelFormat: 'OpenAI'
    skuName: 'Standard'
    skuCapacity: 50
  }
]

// --------------------------------------------------------------------------
// Module 1: Monitoring (Log Analytics + Application Insights)
// --------------------------------------------------------------------------
module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoring-deployment'
  params: {
    location: location
    baseName: baseName
    tags: tags
  }
}

// --------------------------------------------------------------------------
// Module 2: API Management (AI Gateway)
// Deploy APIM first to get its managed identity for RBAC assignments
// --------------------------------------------------------------------------
module apim 'modules/apim.bicep' = {
  name: 'apim-deployment'
  params: {
    location: location
    baseName: baseName
    tags: tags
    publisherEmail: publisherEmail
    publisherName: publisherName
    appInsightsId: monitoring.outputs.appInsightsId
    appInsightsInstrumentationKey: monitoring.outputs.appInsightsInstrumentationKey
    aiServicesEndpoint: aiFoundry.outputs.aiServicesEndpoint
  }
}

// --------------------------------------------------------------------------
// Module 3: Microsoft Foundry (AI Services + Model Deployments)
// Grants APIM managed identity the Cognitive Services User role
// --------------------------------------------------------------------------
module aiFoundry 'modules/ai-foundry.bicep' = {
  name: 'ai-foundry-deployment'
  params: {
    location: location
    baseName: baseName
    tags: tags
    modelDeployments: modelDeployments
    apimPrincipalId: ''  // Will be updated after APIM deployment via role assignment below
  }
}

// --------------------------------------------------------------------------
// Role Assignment: APIM → AI Foundry (Cognitive Services User)
// --------------------------------------------------------------------------
var cognitiveServicesUserRoleId = 'a97b65f3-24c7-4388-baec-2e87135dc908'

resource aiServicesRef 'Microsoft.CognitiveServices/accounts@2024-10-01' existing = {
  name: 'ai-${baseName}'
  dependsOn: [aiFoundry]
}

resource apimToAiFoundryRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(aiServicesRef.id, 'apim-cognitive-services-user', cognitiveServicesUserRoleId)
  scope: aiServicesRef
  properties: {
    principalId: apim.outputs.apimPrincipalId
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesUserRoleId)
    principalType: 'ServicePrincipal'
  }
}

// --------------------------------------------------------------------------
// Module 4: Key Vault (secrets management)
// --------------------------------------------------------------------------
module keyVault 'modules/keyvault.bicep' = {
  name: 'keyvault-deployment'
  params: {
    location: location
    baseName: baseName
    tags: tags
    apimPrincipalId: apim.outputs.apimPrincipalId
  }
}

// --------------------------------------------------------------------------
// Module 5: Backend Pool (load balancing)
// --------------------------------------------------------------------------
module backends 'modules/apim-backends.bicep' = {
  name: 'backends-deployment'
  params: {
    apimServiceName: apim.outputs.apimName
    primaryEndpoint: aiFoundry.outputs.aiServicesEndpoint
  }
}

// --------------------------------------------------------------------------
// Module 6: Tenant Products & Subscriptions (one per tenant)
// --------------------------------------------------------------------------
module tenantProducts 'modules/tenant-product.bicep' = [
  for tenant in tenants: {
    name: 'tenant-${tenant.id}-deployment'
    params: {
      apimServiceName: apim.outputs.apimName
      tenant: tenant
    }
  }
]

// --------------------------------------------------------------------------
// Outputs
// --------------------------------------------------------------------------
@description('APIM Gateway URL — tenants connect here')
output gatewayUrl string = apim.outputs.apimGatewayUrl

@description('APIM service name')
output apimName string = apim.outputs.apimName

@description('AI Foundry endpoint')
output aiFoundryEndpoint string = aiFoundry.outputs.aiServicesEndpoint

@description('Application Insights name')
output appInsightsName string = monitoring.outputs.appInsightsName

@description('Log Analytics workspace name')
output logAnalyticsName string = monitoring.outputs.logAnalyticsName

@description('Key Vault name')
output keyVaultName string = keyVault.outputs.keyVaultName

@description('Number of tenants onboarded')
output tenantCount int = length(tenants)
