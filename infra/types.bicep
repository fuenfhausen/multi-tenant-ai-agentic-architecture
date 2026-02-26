// ============================================================================
// Shared type definitions for the multi-tenant AI Gateway architecture
// ============================================================================

@export()
@description('Configuration for a tenant to onboard into the AI Gateway')
type tenantConfig = {
  @description('Unique identifier for the tenant (lowercase, alphanumeric, hyphens)')
  id: string

  @description('Display name for the tenant')
  displayName: string

  @description('Maximum tokens per minute allowed for this tenant')
  tokensPerMinute: int

  @description('Maximum requests per minute allowed for this tenant')
  requestsPerMinute: int

  @description('Tier of service: basic, standard, premium')
  tier: 'basic' | 'standard' | 'premium'
}

@export()
@description('Configuration for an AI model deployment')
type modelDeploymentConfig = {
  @description('Name of the model deployment')
  name: string

  @description('Model name (e.g., gpt-4o, gpt-4o-mini)')
  modelName: string

  @description('Model version')
  modelVersion: string

  @description('Model format/provider')
  modelFormat: string

  @description('SKU name for the deployment')
  skuName: string

  @description('SKU capacity (TPM in thousands)')
  skuCapacity: int
}
