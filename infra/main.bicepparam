// ============================================================================
// Parameters for Multi-Tenant AI Gateway deployment
// ============================================================================
using './main.bicep'

param baseName = 'mtaigateway'
param publisherEmail = 'admin@contoso.com'
param publisherName = 'Contoso AI Platform'
param location = 'eastus2'

param tags = {
  project: 'multi-tenant-ai-gateway'
  environment: 'production'
  managedBy: 'bicep'
}

// ---------------------------------------------------------------------------
// Tenants — add/remove tenants here to onboard/offboard
// ---------------------------------------------------------------------------
param tenants = [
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

// ---------------------------------------------------------------------------
// Model Deployments
// ---------------------------------------------------------------------------
param modelDeployments = [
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
