# Tenant Onboarding Guide

This guide describes how to onboard a new customer (tenant) into the Multi-Tenant AI Gateway.

---

## Overview

Each tenant in the AI Gateway receives:

| Resource | Purpose |
|----------|---------|
| **APIM Product** | Isolates the tenant's API access and policies |
| **APIM Subscription** | Provides unique API keys for authentication |
| **Named Values** | Stores tenant-specific configuration (TPM, RPM quotas) |
| **Product Policy** | Enforces per-tenant rate limiting, token limits, and context injection |

---

## Option 1: Infrastructure as Code (Recommended)

Add the tenant to the `tenants` array in [infra/main.bicepparam](../infra/main.bicepparam):

```bicep
param tenants = [
  // ... existing tenants ...
  {
    id: 'newcustomer'
    displayName: 'New Customer Inc'
    tokensPerMinute: 15000
    requestsPerMinute: 150
    tier: 'standard'
  }
]
```

Then redeploy:

```bash
az deployment group create \
  --resource-group rg-ai-gateway \
  --template-file infra/main.bicep \
  --parameters infra/main.bicepparam
```

This is the recommended approach because:
- Changes are version-controlled
- Deployments are repeatable and auditable
- All tenants are managed declaratively

---

## Option 2: Script-Based Onboarding

Use the PowerShell onboarding script for ad-hoc tenant creation:

```powershell
./scripts/onboard-tenant.ps1 `
  -TenantId "newcustomer" `
  -TenantDisplayName "New Customer Inc" `
  -TokensPerMinute 15000 `
  -RequestsPerMinute 150 `
  -Tier "standard" `
  -ResourceGroup "rg-ai-gateway"
```

The script will:
1. Create the APIM Product with tenant-specific settings
2. Associate the Azure OpenAI API with the product
3. Create a subscription and generate API keys
4. Set named values for quota configuration
5. Display the API keys (store securely!)

---

## Tenant Configuration

### Service Tiers

| Tier | Tokens/min | Requests/min | Features |
|------|-----------|--------------|----------|
| **Basic** | 5,000 | 50 | Chat completions, embeddings |
| **Standard** | 10,000–25,000 | 100–250 | + Semantic caching |
| **Premium** | 50,000+ | 500+ | + Priority routing, dedicated capacity |

### Quota Adjustment

To update a tenant's quotas after onboarding:

```bash
# Update tokens per minute
az apim nv update \
  --resource-group rg-ai-gateway \
  --service-name apim-mtaigateway \
  --named-value-id "tenant-newcustomer-tpm" \
  --value "25000"

# Update requests per minute
az apim nv update \
  --resource-group rg-ai-gateway \
  --service-name apim-mtaigateway \
  --named-value-id "tenant-newcustomer-rpm" \
  --value "250"
```

---

## Tenant API Access

After onboarding, provide the tenant with:

1. **Gateway URL**: `https://apim-mtaigateway.azure-api.net`
2. **API Key**: The primary subscription key from onboarding
3. **API Path**: `/openai/deployments/{model}/chat/completions?api-version=2024-10-21`

### Example Request

```bash
curl -X POST "https://apim-mtaigateway.azure-api.net/openai/deployments/gpt-4o/chat/completions?api-version=2024-10-21" \
  -H "Content-Type: application/json" \
  -H "api-key: <tenant-subscription-key>" \
  -d '{
    "messages": [
      {"role": "system", "content": "You are a helpful assistant."},
      {"role": "user", "content": "Hello!"}
    ],
    "max_tokens": 100
  }'
```

### Response Headers

The gateway returns these headers for tenant self-monitoring:

| Header | Description |
|--------|-------------|
| `X-Tenant-Id` | Confirms which tenant the request was attributed to |
| `X-Rate-Limit-Remaining-Requests` | Remaining requests in the current window |
| `X-Rate-Limit-Remaining-Tokens` | Remaining tokens in the current window |
| `X-Request-Id` | Unique request tracking ID for support |

---

## Offboarding a Tenant

To remove a tenant:

1. **IaC approach**: Remove the tenant from the `tenants` array in `main.bicepparam` and redeploy
2. **Manual approach**:

```bash
# Delete subscription
az apim subscription delete \
  --resource-group rg-ai-gateway \
  --service-name apim-mtaigateway \
  --subscription-id "sub-tenant-oldcustomer"

# Delete product
az apim product delete \
  --resource-group rg-ai-gateway \
  --service-name apim-mtaigateway \
  --product-id "tenant-oldcustomer" \
  --delete-subscriptions true

# Clean up named values
az apim nv delete --resource-group rg-ai-gateway --service-name apim-mtaigateway --named-value-id "tenant-oldcustomer-tpm"
az apim nv delete --resource-group rg-ai-gateway --service-name apim-mtaigateway --named-value-id "tenant-oldcustomer-rpm"
```

---

## Monitoring Tenants

See the [monitoring queries](../monitoring/queries/) for:

- **Cost analysis**: Per-tenant token costs by model
- **Usage summary**: Request counts, latency, error rates
- **Anomaly detection**: Unusual usage pattern alerts
- **Quota utilization**: How much of each tenant's allocation is being used
