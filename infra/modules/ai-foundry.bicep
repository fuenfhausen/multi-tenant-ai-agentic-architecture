// ============================================================================
// Microsoft Foundry (Azure AI Services) — AI model backends
// ============================================================================

import { modelDeploymentConfig } from '../types.bicep'

@description('Azure region for the AI Foundry resource')
param location string

@description('Base name prefix for resource naming')
param baseName string

@description('Tags to apply to all resources')
param tags object = {}

@description('Model deployments to create')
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

@description('Principal ID of the APIM managed identity to grant Cognitive Services User role')
param apimPrincipalId string = ''

// --------------------------------------------------------------------------
// AI Services resource (Microsoft Foundry / kind: AIServices)
// --------------------------------------------------------------------------
resource aiServices 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: 'ai-${baseName}'
  location: location
  tags: tags
  kind: 'AIServices'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    customSubDomainName: 'ai-${baseName}'
    publicNetworkAccess: 'Enabled'
    disableLocalAuth: false
    apiProperties: {
      statisticsEnabled: false
    }
  }
}

// --------------------------------------------------------------------------
// Model deployments
// --------------------------------------------------------------------------
@batchSize(1)
resource deployments 'Microsoft.CognitiveServices/accounts/deployments@2024-10-01' = [
  for deployment in modelDeployments: {
    parent: aiServices
    name: deployment.name
    sku: {
      name: deployment.skuName
      capacity: deployment.skuCapacity
    }
    properties: {
      model: {
        format: deployment.modelFormat
        name: deployment.modelName
        version: deployment.modelVersion
      }
    }
  }
]

// --------------------------------------------------------------------------
// RBAC: Grant APIM managed identity "Cognitive Services User" role
// --------------------------------------------------------------------------
var cognitiveServicesUserRoleId = 'a97b65f3-24c7-4388-baec-2e87135dc908'

resource apimCognitiveServicesRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(apimPrincipalId)) {
  name: guid(aiServices.id, apimPrincipalId, cognitiveServicesUserRoleId)
  scope: aiServices
  properties: {
    principalId: apimPrincipalId
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesUserRoleId)
    principalType: 'ServicePrincipal'
  }
}

// --------------------------------------------------------------------------
// Outputs
// --------------------------------------------------------------------------
@description('AI Services resource ID')
output aiServicesId string = aiServices.id

@description('AI Services resource name')
output aiServicesName string = aiServices.name

@description('AI Foundry endpoint URL')
output aiServicesEndpoint string = aiServices.properties.endpoint

@description('AI Model Inference endpoint')
output aiModelInferenceEndpoint string = '${aiServices.properties.endpoint}openai/'

@description('AI Services principal ID')
output aiServicesPrincipalId string = aiServices.identity.principalId
