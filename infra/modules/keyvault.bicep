// ============================================================================
// Azure Key Vault for multi-tenant AI Gateway secrets management
// ============================================================================

@description('Azure region for the Key Vault')
param location string

@description('Base name prefix for resource naming')
param baseName string

@description('Tags to apply to all resources')
param tags object = {}

@description('Principal ID of the APIM managed identity for Key Vault access')
param apimPrincipalId string = ''

// --------------------------------------------------------------------------
// Key Vault — stores tenant subscription keys and sensitive configuration
// --------------------------------------------------------------------------
resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: 'kv-${baseName}'
  location: location
  tags: tags
  properties: {
    sku: {
      family: 'A'
      name: 'standard'
    }
    tenantId: subscription().tenantId
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 90
    // Do NOT disable purge protection per Azure best practices
    enablePurgeProtection: true
    networkAcls: {
      defaultAction: 'Allow'
      bypass: 'AzureServices'
    }
  }
}

// --------------------------------------------------------------------------
// RBAC: Grant APIM managed identity "Key Vault Secrets User" role
// --------------------------------------------------------------------------
var keyVaultSecretsUserRoleId = '4633458b-17de-408a-b874-0445c86b69e6'

resource apimKeyVaultRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(apimPrincipalId)) {
  name: guid(keyVault.id, apimPrincipalId, keyVaultSecretsUserRoleId)
  scope: keyVault
  properties: {
    principalId: apimPrincipalId
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', keyVaultSecretsUserRoleId)
    principalType: 'ServicePrincipal'
  }
}

// --------------------------------------------------------------------------
// Outputs
// --------------------------------------------------------------------------
@description('Key Vault resource ID')
output keyVaultId string = keyVault.id

@description('Key Vault name')
output keyVaultName string = keyVault.name

@description('Key Vault URI')
output keyVaultUri string = keyVault.properties.vaultUri
