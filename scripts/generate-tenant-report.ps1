#Requires -Version 7.0
<#
.SYNOPSIS
    Generate a per-tenant AI usage report from Application Insights.

.DESCRIPTION
    Queries Application Insights for token usage, request counts, error rates,
    and estimated costs per tenant. Outputs a summary table and optional CSV.

.PARAMETER ResourceGroup
    Azure resource group containing the Application Insights resource.

.PARAMETER AppInsightsName
    Name of the Application Insights resource.

.PARAMETER Days
    Number of days to look back for the report (default: 30).

.PARAMETER OutputCsv
    Optional path to export the report as CSV.

.EXAMPLE
    ./generate-tenant-report.ps1 `
        -ResourceGroup "rg-ai-gateway" `
        -AppInsightsName "appi-mtaigateway" `
        -Days 30 `
        -OutputCsv "./tenant-report.csv"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ResourceGroup,

    [Parameter(Mandatory = $true)]
    [string]$AppInsightsName,

    [Parameter(Mandatory = $false)]
    [int]$Days = 30,

    [Parameter(Mandatory = $false)]
    [string]$OutputCsv
)

$ErrorActionPreference = 'Stop'

# ============================================================================
# Get Application Insights app ID
# ============================================================================
Write-Host "Querying Application Insights '$AppInsightsName'..." -ForegroundColor Cyan

$appInsights = az monitor app-insights component show `
    --resource-group $ResourceGroup `
    --app $AppInsightsName `
    -o json 2>$null | ConvertFrom-Json

if (-not $appInsights) {
    Write-Error "Application Insights '$AppInsightsName' not found in resource group '$ResourceGroup'."
    return
}

$appId = $appInsights.appId

# ============================================================================
# Run KQL query for tenant usage
# ============================================================================
$kqlQuery = @"
customMetrics
| where name startswith 'aigateway'
| where timestamp > ago(${Days}d)
| extend TenantId = tostring(customDimensions['Tenant ID']),
         Model = tostring(customDimensions['Model'])
| where isnotempty(TenantId) and TenantId != 'unknown'
| summarize
    TotalTokens = sum(value),
    RequestCount = count()
  by TenantId, Model
| extend EstimatedCostUSD = case(
    Model == 'gpt-4o', TotalTokens * 0.000005,
    Model == 'gpt-4o-mini', TotalTokens * 0.00000015,
    Model == 'text-embedding-3-large', TotalTokens * 0.00000013,
    TotalTokens * 0.000001)
| project TenantId, Model, TotalTokens, RequestCount,
    EstimatedCostUSD = round(EstimatedCostUSD, 4)
| order by TenantId asc, EstimatedCostUSD desc
"@

Write-Host "Running usage query (last $Days days)..." -ForegroundColor Cyan

$result = az monitor app-insights query `
    --app $appId `
    --analytics-query $kqlQuery `
    -o json 2>$null | ConvertFrom-Json

if (-not $result -or -not $result.tables -or $result.tables.Count -eq 0) {
    Write-Warning "No usage data found for the specified time range."
    return
}

# ============================================================================
# Parse results into table
# ============================================================================
$table = $result.tables[0]
$columns = $table.columns | ForEach-Object { $_.name }
$rows = $table.rows

$report = @()
foreach ($row in $rows) {
    $obj = [PSCustomObject]@{}
    for ($i = 0; $i -lt $columns.Count; $i++) {
        $obj | Add-Member -NotePropertyName $columns[$i] -NotePropertyValue $row[$i]
    }
    $report += $obj
}

# ============================================================================
# Display report
# ============================================================================
Write-Host "`n============================================" -ForegroundColor Green
Write-Host " Multi-Tenant AI Usage Report" -ForegroundColor Green
Write-Host " Period: Last $Days days" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Green
Write-Host ""

$report | Format-Table -AutoSize

# Summary
$totalTokens = ($report | Measure-Object -Property TotalTokens -Sum).Sum
$totalCost = ($report | Measure-Object -Property EstimatedCostUSD -Sum).Sum
$tenantCount = ($report | Select-Object -Property TenantId -Unique).Count

Write-Host "--------------------------------------------"
Write-Host "  Total Tenants:        $tenantCount"
Write-Host "  Total Tokens:         $($totalTokens.ToString('N0'))"
Write-Host "  Total Est. Cost:      `$$($totalCost.ToString('N4'))"
Write-Host "--------------------------------------------"

# ============================================================================
# Export CSV (optional)
# ============================================================================
if ($OutputCsv) {
    $report | Export-Csv -Path $OutputCsv -NoTypeInformation
    Write-Host "`nReport exported to: $OutputCsv" -ForegroundColor Green
}
