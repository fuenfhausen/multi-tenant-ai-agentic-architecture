# Multi-Tenant AI Gateway Architecture

A production-ready, multi-tenant AI Gateway built on **Azure API Management (APIM)** and **Microsoft Foundry (Azure AI Foundry)** that provides tenant isolation, usage monitoring, cost tracking, and data segregation for AI workloads.

---

## Architecture Overview

```
┌──────────────────────────────────────────────────────────────────────────────┐
│                          TENANT APPLICATIONS                                 │
│                                                                              │
│   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐   │
│   │  Tenant A    │   │  Tenant B    │   │  Tenant C    │   │  Tenant N    │   │
│   │  App/Agent   │   │  App/Agent   │   │  App/Agent   │   │  App/Agent   │   │
│   └──────┬──────┘   └──────┬──────┘   └──────┬──────┘   └──────┬──────┘   │
│          │                  │                  │                  │          │
│          │  Subscription    │  Subscription    │  Subscription    │          │
│          │  Key + Tenant ID │  Key + Tenant ID │  Key + Tenant ID │          │
└──────────┼──────────────────┼──────────────────┼──────────────────┼──────────┘
           │                  │                  │                  │
           ▼                  ▼                  ▼                  ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                     AZURE API MANAGEMENT (AI GATEWAY)                        │
│                          Basicv2 SKU                                         │
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐  │
│  │                        INBOUND POLICIES                                │  │
│  │                                                                        │  │
│  │  1. Tenant Identification & Validation                                 │  │
│  │     ├─ Extract tenant ID from subscription / JWT / header              │  │
│  │     └─ Validate tenant against registered tenants                      │  │
│  │                                                                        │  │
│  │  2. Rate Limiting & Quota Enforcement                                  │  │
│  │     ├─ Token-per-minute limits (per tenant)                            │  │
│  │     ├─ Request rate limits (per tenant)                                │  │
│  │     └─ Burst protection                                                │  │
│  │                                                                        │  │
│  │  3. Content Safety                                                     │  │
│  │     ├─ Prompt shield (jailbreak detection)                             │  │
│  │     └─ Category filtering (Hate, Sexual, SelfHarm, Violence)           │  │
│  │                                                                        │  │
│  │  4. Tenant Context Injection                                           │  │
│  │     ├─ Set tenant-specific backend routing                             │  │
│  │     └─ Inject tenant metadata into requests                            │  │
│  │                                                                        │  │
│  │  5. Semantic Caching (per-tenant)                                      │  │
│  │     └─ Cache similar prompts scoped by tenant                          │  │
│  │                                                                        │  │
│  │  6. Token Metrics Emission                                             │  │
│  │     └─ Emit per-tenant token usage to Application Insights             │  │
│  └────────────────────────────────────────────────────────────────────────┘  │
│                                                                              │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐       │
│  │  Product:    │  │  Product:    │  │  Product:    │  │  Product:    │       │
│  │  Tenant A    │  │  Tenant B    │  │  Tenant C    │  │  Tenant N    │       │
│  │  ──────────  │  │  ──────────  │  │  ──────────  │  │  ──────────  │       │
│  │  Quota: 10K  │  │  Quota: 50K  │  │  Quota: 25K  │  │  Quota: ...  │       │
│  │  TPM/tenant  │  │  TPM/tenant  │  │  TPM/tenant  │  │  TPM/tenant  │       │
│  └──────┬──────┘  └──────┬──────┘  └──────┬──────┘  └──────┬──────┘       │
│         └─────────────────┴─────────────────┴─────────────────┘              │
│                                      │                                       │
│                          Managed Identity Auth                               │
│                                      │                                       │
└──────────────────────────────────────┼───────────────────────────────────────┘
                                       │
                                       ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                        MICROSOFT FOUNDRY (AI BACKENDS)                       │
│                                                                              │
│  ┌──────────────────────────────┐  ┌──────────────────────────────┐         │
│  │   AI Foundry Resource        │  │    AI Foundry Resource        │         │
│  │   (Region: East US 2)        │  │    (Region: West US 2)        │         │
│  │                              │  │                                │         │
│  │  ┌────────────────────────┐  │  │  ┌────────────────────────┐   │         │
│  │  │ GPT-4o Deployment      │  │  │  │ GPT-4o Deployment      │   │         │
│  │  │ GPT-4o-mini Deployment │  │  │  │ GPT-4o-mini Deployment │   │         │
│  │  │ Embeddings Deployment  │  │  │  │ Embeddings Deployment  │   │         │
│  │  └────────────────────────┘  │  │  └────────────────────────┘   │         │
│  └──────────────────────────────┘  └──────────────────────────────┘         │
│                                                                              │
│                    Backend Pool (Load Balanced + Failover)                    │
└──────────────────────────────────────────────────────────────────────────────┘
                                       │
┌──────────────────────────────────────┼───────────────────────────────────────┐
│                     OBSERVABILITY & MONITORING                                │
│                                                                              │
│  ┌──────────────────────────────┐  ┌──────────────────────────────┐         │
│  │   Application Insights       │  │    Log Analytics Workspace    │         │
│  │                              │  │                                │         │
│  │  • Token usage per tenant    │  │  • Detailed request logs       │         │
│  │  • Request latency           │  │  • Cost allocation queries     │         │
│  │  • Error rates per tenant    │  │  • Tenant usage dashboards     │         │
│  │  • Cost metrics              │  │  • Anomaly detection           │         │
│  └──────────────────────────────┘  └──────────────────────────────┘         │
│                                                                              │
│  ┌──────────────────────────────┐  ┌──────────────────────────────┐         │
│  │   Azure Monitor Alerts       │  │    Azure Key Vault             │         │
│  │                              │  │                                │         │
│  │  • Quota threshold alerts    │  │  • Tenant API keys             │         │
│  │  • Error rate alerts         │  │  • Backend credentials         │         │
│  │  • Cost budget alerts        │  │  • Certificates                │         │
│  └──────────────────────────────┘  └──────────────────────────────┘         │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## Key Design Principles

### 1. Tenant Isolation via APIM Products & Subscriptions

Each tenant gets a dedicated **APIM Product** with its own:
- **Subscription key** for authentication
- **Token-per-minute (TPM) quota** for cost control
- **Request rate limits** for fair usage
- **API access scope** defining which models/APIs the tenant can access

### 2. Usage Monitoring & Cost Tracking

- **Token metrics** emitted per-tenant via `azure-openai-emit-token-metric` policy
- **Custom dimensions** include Tenant ID, Model, and API for granular cost attribution
- **Application Insights** collects all metrics for real-time dashboards
- **Log Analytics** stores detailed logs for historical cost analysis and chargeback
- **KQL queries** provided for per-tenant cost dashboards and anomaly detection

### 3. Data & Processing Segregation

- **Request/response isolation**: Each tenant's data flows through tenant-scoped policies
- **No cross-tenant data leakage**: Semantic caching is scoped by tenant ID
- **Separate logging contexts**: Tenant ID is injected into every log entry
- **Content safety**: Per-tenant content filtering with configurable thresholds
- **Backend routing**: Option to route tenants to dedicated AI Foundry resources

---

## Project Structure

```
multi-tenant-ai-agentic-architecture/
├── README.md                          # This file
├── azure.yaml                         # Azure Developer CLI configuration
│
├── infra/                             # Infrastructure as Code (Terraform)
│   ├── providers.tf                   # Provider configuration (azurerm + azapi)
│   ├── variables.tf                   # Input variable definitions
│   ├── terraform.tfvars               # Default parameter values
│   ├── main.tf                        # Main orchestrator
│   ├── outputs.tf                     # Root outputs
│   └── modules/
│       ├── apim/
│       │   └── main.tf                # API Management gateway (azapi, Basicv2)
│       ├── ai-foundry/
│       │   └── main.tf                # Microsoft Foundry / AI Services
│       ├── monitoring/
│       │   └── main.tf                # App Insights + Log Analytics
│       ├── keyvault/
│       │   └── main.tf                # Key Vault for secrets
│       ├── tenant-product/
│       │   ├── main.tf                # Per-tenant product & subscription
│       │   └── tenant-policy.xml.tftpl # Tenant policy template
│       └── apim-backends/
│           └── main.tf                # Backend pool configuration
│
├── policies/                          # APIM Policy files
│   ├── global-policy.xml              # Global gateway policy
│   └── api-policy.xml                 # API-level multi-tenant policy
│
├── monitoring/                        # Observability
│   ├── dashboards/
│   │   └── tenant-usage-dashboard.json  # Azure Dashboard definition
│   └── queries/
│       ├── tenant-cost-analysis.kql     # Per-tenant cost breakdown
│       ├── tenant-usage-summary.kql     # Usage summary across tenants
│       ├── anomaly-detection.kql        # Unusual usage patterns
│       └── quota-utilization.kql        # Quota utilization tracking
│
├── scripts/                           # Operational scripts
│   ├── onboard-tenant.ps1             # Tenant onboarding automation
│   └── generate-tenant-report.ps1     # Usage report generation
│
└── docs/
    └── tenant-onboarding-guide.md     # Guide for onboarding new tenants
```

---

## Quick Start

### Prerequisites
- Azure subscription
- Azure CLI installed and authenticated (`az login`)
- Azure Developer CLI (`azd`) installed
- PowerShell 7+

### Deploy

```bash
# Login to Azure
az login

# Create the resource group
az group create --name rg-mtaigateway --location eastus2

# Initialize Terraform
cd infra
terraform init

# Review the deployment plan
terraform plan -out=tfplan

# Apply the infrastructure
terraform apply tfplan
```

Alternatively, using Azure Developer CLI:

```bash
azd auth login
azd provision
```

### Onboard a New Tenant

```powershell
./scripts/onboard-tenant.ps1 `
  -TenantId "contoso" `
  -TenantDisplayName "Contoso Corp" `
  -TokensPerMinute 10000 `
  -RequestsPerMinute 100 `
  -ResourceGroup "rg-ai-gateway"
```

---

## Monitoring & Cost Allocation

### Per-Tenant Token Usage (KQL)

```kql
customMetrics
| where name == "openai.token.usage"
| extend TenantId = tostring(customDimensions["Tenant ID"])
| summarize TotalTokens = sum(value) by TenantId, bin(timestamp, 1h)
| order by TenantId, timestamp desc
```

### Cost Estimation per Tenant

```kql
customMetrics
| where name == "openai.token.usage"
| extend TenantId = tostring(customDimensions["Tenant ID"]),
         Model = tostring(customDimensions["Model"])
| summarize TotalTokens = sum(value) by TenantId, Model, bin(timestamp, 1d)
| extend EstimatedCostUSD = case(
    Model == "gpt-4o", TotalTokens * 0.000005,
    Model == "gpt-4o-mini", TotalTokens * 0.00000015,
    TotalTokens * 0.000001)
| order by EstimatedCostUSD desc
```

---

## Security

- **Managed Identity**: APIM authenticates to AI Foundry backends using system-assigned managed identity (no API keys)
- **Key Vault**: Tenant subscription keys and sensitive configuration stored in Azure Key Vault
- **Content Safety**: Built-in content filtering with jailbreak detection protects all tenants
- **Network Isolation**: Optional VNet integration for private connectivity
- **RBAC**: Fine-grained role assignments scoped per resource

---

## License

MIT
