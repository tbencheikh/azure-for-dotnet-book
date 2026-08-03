# Monitoring et Observabilite

## Ce que tu vas apprendre
- La stack **Azure Monitor**: Metrics, Logs (Log Analytics), Application Insights, Alerts.
- Le langage **KQL** (Kusto) — les 10 requetes qui servent tous les jours.
- Comment brancher une **API .NET + Function App** sur App Insights (avec OpenTelemetry).
- Alerting: **action groups**, log alerts, metric alerts, dynamic thresholds.
- Workbooks et dashboards.

## 1. La stack

```text
+------- Sources -------+     +--- Ingest ---+    +--- Store ---+
| App Insights SDK      |     |              |    | Log         |
| Diagnostic Settings   | --> |  Azure       | -> | Analytics   |
| VM Insights           |     |  Monitor     |    | Workspace   |
| Container Insights    |     |              |    |             |
+-----------------------+     +--------------+    +-------------+
                                                        |
                                +-----------------------+-------------------+
                                v                        v                   v
                        +--------------+         +--------------+   +---------------+
                        | Metrics      |         | Alerts       |   | Workbooks/    |
                        | (near-real)  |         | + Actions    |   | Dashboards    |
                        +--------------+         +--------------+   +---------------+
```

## 2. Les 4 piliers

| Signal | Source | Stockage | Latence |
|---|---|---|---|
| **Metrics** | Platform + custom | Time-series store | Near real-time (1 min) |
| **Logs** | Diagnostic settings, App Insights, agents | Log Analytics Workspace | 30-60s |
| **Traces** (distributed) | App Insights / OpenTelemetry | Log Analytics | 30-60s |
| **Activity logs** | Azure Resource Manager | Log Analytics | 1-5 min |

## 3. Instrumenter une API .NET (OpenTelemetry)

Nuget (le combo recommande 2026):
```
dotnet add package Azure.Monitor.OpenTelemetry.AspNetCore
```

`Program.cs`:
```csharp
using Azure.Monitor.OpenTelemetry.AspNetCore;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddOpenTelemetry()
    .UseAzureMonitor(o =>
    {
        o.ConnectionString = builder.Configuration["APPLICATIONINSIGHTS_CONNECTION_STRING"];
    });

var app = builder.Build();

app.MapGet("/orders/{id}", (Guid id, ILogger<Program> log) =>
{
    log.LogInformation("Fetching order {OrderId}", id);
    return Results.Ok(new { id });
});

app.Run();
```

Ca capture automatiquement:
- Requetes HTTP entrantes/sortantes.
- SQL / HttpClient dependencies.
- Exceptions non gerees.
- Logs `ILogger` -> `traces` table.

## 4. Function App

```csharp
services.AddApplicationInsightsTelemetryWorkerService();
services.ConfigureFunctionsApplicationInsights();
```

App setting: `APPLICATIONINSIGHTS_CONNECTION_STRING=<connstr>` (peut venir de KV).

## 5. KQL: les 10 requetes du quotidien

Log Analytics parle **KQL**.

### 5.1 Requetes echouees d'une API
```kql
requests
| where success == false and timestamp > ago(1h)
| summarize count() by resultCode, operation_Name
| order by count_ desc
```

### 5.2 P95 latence par endpoint
```kql
requests
| where timestamp > ago(24h)
| summarize p95=percentile(duration, 95), avg=avg(duration) by operation_Name
| order by p95 desc
```

### 5.3 Exceptions groupees
```kql
exceptions
| where timestamp > ago(24h)
| summarize count() by problemId, type
| top 20 by count_
```

### 5.4 Dependencies SQL lentes
```kql
dependencies
| where type == "SQL" and duration > 500
| project timestamp, target, data, duration, success
| order by duration desc
```

### 5.5 Requetes lentes suivies dans le trace complet
```kql
requests
| where duration > 1000
| project operation_Id, name, duration
| join kind=inner (
    dependencies | project operation_Id, dep=name, ddur=duration
) on operation_Id
```

### 5.6 Cold starts Function
```kql
traces
| where message startswith "Host started"
| summarize count() by cloud_RoleInstance, bin(timestamp, 1h)
```

### 5.7 Users actifs / DAU
```kql
pageViews
| summarize dcount(user_Id) by bin(timestamp, 1d)
```

### 5.8 Logs custom filtres par correlation
```kql
traces
| where operation_Id == "0HN12345"
| order by timestamp asc
```

### 5.9 Metriques agregees Azure
```kql
AzureMetrics
| where ResourceProvider == "MICROSOFT.WEB" and MetricName == "CpuPercentage"
| summarize avg(Average) by Resource, bin(TimeGenerated, 5m)
```

### 5.10 Activity log (qui a change quoi)
```kql
AzureActivity
| where ActivityStatusValue == "Success" and OperationNameValue contains "write"
| project TimeGenerated, Caller, ResourceGroup, Resource, OperationNameValue
| take 100
```

## 6. Alerting

### Metric alert
Ex: CPU App Service > 80% pendant 10 min.
- Signal: `CpuPercentage`
- Condition: aggregate `Avg` > 80 sur 10 min
- Action group: email + Teams + PagerDuty webhook

### Log alert (KQL)
Ex: > 10 exceptions 5xx en 5 min.
```kql
requests
| where success == false and resultCode startswith "5"
| summarize count() by bin(timestamp, 5m)
```
Condition: count > 10.

### Dynamic thresholds
Azure calcule automatiquement le seuil selon l'historique. Ideal pour metriques a saisonnalite (traffic, CPU).

## 7. Action Groups

Regroupe les destinataires d'une alerte:
- Email / SMS.
- Webhook (Teams, PagerDuty, custom).
- Function App.
- Logic App.
- ITSM connector.

Un action group -> reutilisable dans N alertes.

## 8. Terraform (Log Analytics + App Insights + alert)

```hcl
resource "azurerm_log_analytics_workspace" "law" {
  name                = "law-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "PerGB2018"
  retention_in_days   = 90
}

resource "azurerm_application_insights" "ai" {
  name                = "ai-api-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  workspace_id        = azurerm_log_analytics_workspace.law.id
  application_type    = "web"
}

resource "azurerm_monitor_action_group" "team" {
  name                = "ag-team"
  resource_group_name = azurerm_resource_group.rg.name
  short_name          = "team"
  email_receiver {
    name          = "sre"
    email_address = "sre@contoso.com"
  }
}

resource "azurerm_monitor_metric_alert" "cpu" {
  name                = "alert-cpu-app"
  resource_group_name = azurerm_resource_group.rg.name
  scopes              = [azurerm_linux_web_app.api.id]
  criteria {
    metric_namespace = "Microsoft.Web/sites"
    metric_name      = "CpuPercentage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }
  window_size = "PT10M"
  frequency   = "PT5M"
  action { action_group_id = azurerm_monitor_action_group.team.id }
}
```

## 9. Workbooks et dashboards

- **Workbook**: rapport interactif avec KQL + params + graphiques. Reutilisable et partageable.
- **Azure Dashboard**: tableau de bord "post-it" (tuiles metrics, log queries).
- **Grafana** (Azure Managed Grafana): pour orgs qui prefereent Grafana.

## 10. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Logs manquants apres deploy | Connection string App Insights KO | Verifier `APPLICATIONINSIGHTS_CONNECTION_STRING` |
| Sampling coupe des events | Adaptive sampling agressif | Ajuster `MaxTelemetryItemsPerSecond` |
| Retention 30j perdue apres delete | Retention pas configuree | Set retention explicit + archives |
| Cost log analytics | Trop de logs | Sampling + filter + basic logs tier |
| Alertes qui spamment | Pas de dedup | `auto_mitigate`, dynamic threshold |
| Correlation manquante | Distributed tracing pas active | OpenTelemetry propagation W3C |

## 11. Bonnes pratiques
- **Un workspace par environnement** (prod/dev) ou plus centralise selon la governance.
- Retention 90j min en prod.
- **OpenTelemetry** partout (standard, portable).
- Structured logging (`log.LogInformation("Order {OrderId} paid", id)`).
- Toujours propager `traceparent` W3C entre services.
- Alertes actionnables uniquement (pas de bruit).
- SLO/SLI documentes + workbooks dedies.
- Archives long-term dans Storage (compliance).

## 12. Exercices
1. Instrumente une API .NET avec Azure Monitor OpenTelemetry. Verifie que dependencies SQL/HTTP apparaissent.
2. Ecris les 5 premieres KQL du chapitre.
3. Cree un alert metric CPU + un log alert erreurs 5xx, avec action group email.
4. Fais un workbook "Health API" avec 3 tuiles: RPS, P95, error rate.
5. Bonus: envoie tes logs App Service vers Log Analytics via Diagnostic Settings et jointe avec App Insights.








