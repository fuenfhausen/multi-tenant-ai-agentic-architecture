#Requires -Version 7.0
<#
.SYNOPSIS
    Onboard a new tenant into the Multi-Tenant AI Gateway.

.DESCRIPTION
    Creates an APIM Product, Subscription, and Named Values for a new tenant.
    This script can be used to add tenants after the initial infrastructure deployment,
    or as a standalone onboarding tool for operational workflows.

.PARAMETER TenantId
    Unique identifier for the tenant (lowercase, alphanumeric, hyphens only).

.PARAMETER TenantDisplayName
    Human-readable display name for the tenant.

.PARAMETER TokensPerMinute
    Maximum tokens per minute allocated to this tenant.

.PARAMETER RequestsPerMinute
    Maximum requests per minute allocated to this tenant.

.PARAMETER Tier
    Service tier: basic, standard, or premium.

.PARAMETER ResourceGroup
    Azure resource group containing the APIM instance.

.PARAMETER ApimServiceName
    Name of the APIM service instance.

.EXAMPLE
    ./onboard-tenant.ps1 `
        -TenantId "northwind" `
        -TenantDisplayName "Northwind Traders" `
        -TokensPerMinute 20000 `
        -RequestsPerMinute 200 `
        -Tier "standard" `
        -ResourceGroup "rg-ai-gateway" `
        -ApimServiceName "apim-mtaigateway"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9][a-z0-9-]{1,48}[a-z0-9]$')]
    [string]$TenantId,

    [Parameter(Mandatory = $true)]
    [string]$TenantDisplayName,

    [Parameter(Mandatory = $false)]
    [int]$TokensPerMinute = 10000,

    [Parameter(Mandatory = $false)]
    [int]$RequestsPerMinute = 100,

    [Parameter(Mandatory = $false)]
    [ValidateSet('basic', 'standard', 'premium')]
    [string]$Tier = 'standard',

    [Parameter(Mandatory = $true)]
    [string]$ResourceGroup,

    [Parameter(Mandatory = $false)]
    [string]$ApimServiceName
)

$ErrorActionPreference = 'Stop'

# ============================================================================
# Resolve APIM service name if not provided
# ============================================================================
if (-not $ApimServiceName) {
    Write-Host "Discovering APIM instance in resource group '$ResourceGroup'..." -ForegroundColor Cyan
    $apimInstances = az apim list --resource-group $ResourceGroup --query "[].name" -o tsv 2>&1
    if ($LASTEXITCODE -ne 0 -or -not $apimInstances) {
        Write-Error "No APIM instance found in resource group '$ResourceGroup'. Please specify -ApimServiceName."
        return
    }
    $ApimServiceName = ($apimInstances -split "`n")[0].Trim()
    Write-Host "Found APIM instance: $ApimServiceName" -ForegroundColor Green
}

# ============================================================================
# Validate tenant doesn't already exist
# ============================================================================
Write-Host "`nChecking if tenant '$TenantId' already exists..." -ForegroundColor Cyan
$existingProduct = az apim product show `
    --resource-group $ResourceGroup `
    --service-name $ApimServiceName `
    --product-id "tenant-$TenantId" `
    2>$null

if ($existingProduct) {
    Write-Warning "Tenant '$TenantId' already exists. Use update operations to modify."
    return
}

# ============================================================================
# Create APIM Product for the tenant
# ============================================================================
Write-Host "`nCreating APIM Product for tenant '$TenantId'..." -ForegroundColor Cyan
az apim product create `
    --resource-group $ResourceGroup `
    --service-name $ApimServiceName `
    --product-id "tenant-$TenantId" `
    --display-name "$TenantDisplayName - AI Gateway" `
    --description "AI Gateway access for tenant: $TenantDisplayName ($TenantId). Tier: $Tier. TPM: $TokensPerMinute." `
    --subscription-required true `
    --approval-required false `
    --state published `
    --legal-terms "Usage is monitored and billed per tenant agreement. Token usage is metered." `
    -o none

if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to create product for tenant '$TenantId'."
    return
}
Write-Host "Product created." -ForegroundColor Green

# ============================================================================
# Associate Azure OpenAI API with the tenant product
# ============================================================================
Write-Host "Associating Azure OpenAI API with tenant product..." -ForegroundColor Cyan
az apim product api add `
    --resource-group $ResourceGroup `
    --service-name $ApimServiceName `
    --product-id "tenant-$TenantId" `
    --api-id "azure-openai-api" `
    -o none

if ($LASTEXITCODE -ne 0) {
    Write-Warning "Failed to associate API. The API 'azure-openai-api' may not exist yet."
}
Write-Host "API associated." -ForegroundColor Green

# ============================================================================
# Create Subscription for the tenant
# ============================================================================
Write-Host "Creating subscription for tenant '$TenantId'..." -ForegroundColor Cyan
$subscriptionResult = az apim subscription create `
    --resource-group $ResourceGroup `
    --service-name $ApimServiceName `
    --subscription-id "sub-tenant-$TenantId" `
    --display-name "$TenantDisplayName Subscription" `
    --scope "/products/tenant-$TenantId" `
    --state active `
    -o json | ConvertFrom-Json

if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to create subscription for tenant '$TenantId'."
    return
}
Write-Host "Subscription created." -ForegroundColor Green

# ============================================================================
# Create Named Values for tenant-specific configuration
# ============================================================================
Write-Host "Setting tenant quota named values..." -ForegroundColor Cyan

az apim nv create `
    --resource-group $ResourceGroup `
    --service-name $ApimServiceName `
    --named-value-id "tenant-$TenantId-tpm" `
    --display-name "tenant-$TenantId-tpm" `
    --value "$TokensPerMinute" `
    --tags "tenant" "$TenantId" "quota" `
    -o none 2>$null

az apim nv create `
    --resource-group $ResourceGroup `
    --service-name $ApimServiceName `
    --named-value-id "tenant-$TenantId-rpm" `
    --display-name "tenant-$TenantId-rpm" `
    --value "$RequestsPerMinute" `
    --tags "tenant" "$TenantId" "quota" `
    -o none 2>$null

Write-Host "Named values set." -ForegroundColor Green

# ============================================================================
# Retrieve and display subscription keys
# ============================================================================
Write-Host "`nRetrieving subscription keys..." -ForegroundColor Cyan
$keys = az apim subscription keys list `
    --resource-group $ResourceGroup `
    --service-name $ApimServiceName `
    --subscription-id "sub-tenant-$TenantId" `
    -o json 2>$null | ConvertFrom-Json

# ============================================================================
# Summary
# ============================================================================
Write-Host "`n============================================" -ForegroundColor Green
Write-Host " Tenant Onboarded Successfully!" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Green
Write-Host ""
Write-Host "  Tenant ID:          $TenantId"
Write-Host "  Display Name:       $TenantDisplayName"
Write-Host "  Tier:               $Tier"
Write-Host "  Tokens/min:         $TokensPerMinute"
Write-Host "  Requests/min:       $RequestsPerMinute"
Write-Host "  Product:            tenant-$TenantId"
Write-Host "  Subscription:       sub-tenant-$TenantId"
Write-Host ""

if ($keys) {
    Write-Host "  Primary Key:        $($keys.primaryKey)" -ForegroundColor Yellow
    Write-Host "  Secondary Key:      $($keys.secondaryKey)" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  Store these keys securely! They will not be displayed again." -ForegroundColor Red
}

Write-Host ""
Write-Host "  Next steps:" -ForegroundColor Cyan
Write-Host "    1. Share the primary key with the tenant"
Write-Host "    2. Configure product-level policy for rate limiting"
Write-Host "    3. Verify access: curl -H 'api-key: <key>' https://<apim>.azure-api.net/openai/..."
Write-Host ""
