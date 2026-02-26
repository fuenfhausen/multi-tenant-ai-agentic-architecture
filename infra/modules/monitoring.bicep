// ============================================================================
// Application Insights + Log Analytics for multi-tenant AI Gateway monitoring
// ============================================================================

@description('Azure region for all monitoring resources')
param location string

@description('Base name prefix for resource naming')
param baseName string

@description('Tags to apply to all resources')
param tags object = {}

// --------------------------------------------------------------------------
// Log Analytics Workspace — stores all diagnostic logs and custom metrics
// --------------------------------------------------------------------------
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-${baseName}'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 90
    features: {
      enableLogAccessUsingOnlyResourcePermissions: true
    }
    workspaceCapping: {
      dailyQuotaGb: 5
    }
  }
}

// --------------------------------------------------------------------------
// Application Insights — collects APIM metrics, token usage, and traces
// --------------------------------------------------------------------------
resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: 'appi-${baseName}'
  location: location
  tags: tags
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logAnalytics.id
    RetentionInDays: 90
    IngestionMode: 'LogAnalytics'
    publicNetworkAccessForIngestion: 'Enabled'
    publicNetworkAccessForQuery: 'Enabled'
  }
}

// --------------------------------------------------------------------------
// Outputs
// --------------------------------------------------------------------------
@description('Application Insights resource ID')
output appInsightsId string = appInsights.id

@description('Application Insights instrumentation key')
output appInsightsInstrumentationKey string = appInsights.properties.InstrumentationKey

@description('Application Insights connection string')
output appInsightsConnectionString string = appInsights.properties.ConnectionString

@description('Application Insights resource name')
output appInsightsName string = appInsights.name

@description('Log Analytics workspace ID')
output logAnalyticsId string = logAnalytics.id

@description('Log Analytics workspace name')
output logAnalyticsName string = logAnalytics.name

@description('Log Analytics workspace customer ID (for queries)')
output logAnalyticsCustomerId string = logAnalytics.properties.customerId
