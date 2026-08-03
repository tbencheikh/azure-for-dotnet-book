# Function App

## Ce que tu vas apprendre
- Les 3 **hosting plans**: Consumption, Premium, Dedicated (App Service Plan) + Flex Consumption.
- Le **modele isolated worker** (.NET 8/9) et pourquoi c'est le standard.
- Les **triggers** et **bindings** courants: HTTP, Timer, Blob, Queue, Service Bus, Event Grid.
- Comment brancher une Function App sur Storage/Service Bus en **Managed Identity** (sans connection string).
- Deploiement, monitoring, cold start.

## 1. Modele mental

```text
+--- Trigger ---+     +----- Function Runtime -----+     +--- Bindings (out) ---+
|  HTTP request | --> |  isolated worker (.NET 9)  | --> |  Blob write          |
|  Timer 5min   |     |  Ta classe C#              |     |  Service Bus msg     |
|  Blob created |     |                            |     |  SignalR broadcast   |
|  SB message   |     +----------------------------+     +----------------------+
+---------------+                    |
                                     v
                              Application Insights
```

Un **trigger** demarre la fonction (obligatoire, 1 seul). Les **bindings** sont des IO declaratives injectees en parametres.

## 2. Hosting plans

| Plan | Cold start | Scale | Prix | Cas |
|---|---|---|---|---|
| **Consumption** (Y1) | Oui | Auto, 0 -> N | Pay per exec + GB-s | Sporadique, events rares |
| **Flex Consumption** | Faible | Auto, always-ready instances | Pay per exec + baseline | Nouveau standard, remplace Premium |
| **Premium** (EP1-EP3) | Non | Auto, pre-warmed | Instance / heure | Trafic soutenu, VNet |
| **Dedicated** (App Service Plan) | Non | Manuel/autoscale | Plan | Mutualiser avec des App Services |

Regle 2026: **Flex Consumption** par defaut (VNet OK, scale to zero, cold start faible).

## 3. Isolated worker (.NET 9)

Depuis .NET 8+, on utilise le modele **isolated**: la Function tourne dans son propre process (pas dans le host). Avantages: DI complete, tu choisis .NET, packages plus libres.

`Program.cs`:
```csharp
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.DependencyInjection;
using Azure.Identity;
using Azure.Storage.Blobs;

var host = new HostBuilder()
    .ConfigureFunctionsWorkerDefaults()
    .ConfigureServices(services =>
    {
        services.AddApplicationInsightsTelemetryWorkerService();
        services.ConfigureFunctionsApplicationInsights();
        services.AddSingleton(sp =>
            new BlobServiceClient(
                new Uri(Environment.GetEnvironmentVariable("BLOB_URI")!),
                new DefaultAzureCredential()));
    })
    .Build();

await host.RunAsync();
```

## 4. Triggers courants

### HTTP
```csharp
public class OrdersApi
{
    [Function("GetOrder")]
    public HttpResponseData Run(
        [HttpTrigger(AuthorizationLevel.Function, "get", Route = "orders/{id}")] HttpRequestData req,
        string id)
    {
        var res = req.CreateResponse(HttpStatusCode.OK);
        res.WriteAsJsonAsync(new { id, status = "shipped" });
        return res;
    }
}
```

### Timer (cron NCRONTAB)
```csharp
[Function("Cleanup")]
public async Task Run([TimerTrigger("0 0 3 * * *")] TimerInfo timer) // 3h du matin
{
    // clean old blobs
}
```

### Service Bus (avec MI, pas de connection string)
```csharp
[Function("HandleOrder")]
public async Task Run(
    [ServiceBusTrigger("orders", Connection = "ServiceBus")] string message,
    FunctionContext ctx)
{
    var log = ctx.GetLogger<OrderHandler>();
    log.LogInformation("Order recu: {msg}", message);
}
```

App settings pour MI:
```
ServiceBus__fullyQualifiedNamespace = sb-orders-prod.servicebus.windows.net
```
Le double underscore + suffixe `fullyQualifiedNamespace` = MI mode. Aucune connection string.

### Blob trigger + Output binding
```csharp
public class ThumbnailFunction
{
    [Function("MakeThumbnail")]
    [BlobOutput("thumbnails/{name}", Connection = "Storage")]
    public byte[] Run(
        [BlobTrigger("uploads/{name}", Connection = "Storage")] byte[] input,
        string name)
    {
        return Resize(input, 200, 200);
    }
    private static byte[] Resize(byte[] i, int w, int h) => i; // demo
}
```

## 5. Managed Identity partout

App settings type pour une Function en MI:
```
AzureWebJobsStorage__accountName = stfuncprod
ServiceBus__fullyQualifiedNamespace = sb-prod.servicebus.windows.net
CosmosDb__accountEndpoint = https://cosmos-prod.documents.azure.com/
KEYVAULT_URI = https://kv-prod.vault.azure.net/
AZURE_CLIENT_ID = <user-assigned-mi-client-id>
```

RBAC a donner a la MI:
- `Storage Blob Data Owner` sur le Storage (pour `AzureWebJobsStorage`).
- `Azure Service Bus Data Receiver` / `Sender`.
- `Key Vault Secrets User`.

## 6. Deploiement

### Zip deploy
```bash
func azure functionapp publish func-orders-prod --dotnet-isolated
```

### Terraform (Flex Consumption)
```hcl
resource "azurerm_service_plan" "flex" {
  name                = "asp-func-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  os_type             = "Linux"
  sku_name            = "FC1"
}

resource "azurerm_function_app_flex_consumption" "func" {
  name                = "func-orders-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  service_plan_id     = azurerm_service_plan.flex.id
  storage_container_endpoint = "${azurerm_storage_account.st.primary_blob_endpoint}deploy"
  storage_authentication_type = "SystemAssignedIdentity"
  runtime_name    = "dotnet-isolated"
  runtime_version = "9.0"

  identity { type = "SystemAssigned" }

  site_config {}
  app_settings = {
    ServiceBus__fullyQualifiedNamespace = azurerm_servicebus_namespace.sb.endpoint
  }
}
```

## 7. Cas d'usage reels
1. **API HTTP legere**: 100 endpoints, scale to zero, Flex Consumption.
2. **Event-driven**: Service Bus trigger, retry auto + DLQ.
3. **Batch nightly**: Timer trigger + Storage output.
4. **Webhook Stripe/GitHub**: HTTP trigger + signature check.
5. **File processing**: Blob trigger (via Event Grid, pas polling) + output vers Cosmos.

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Cold start 5-15s | Consumption + assemblies lourds | Passer Flex/Premium ou ReadyToRun (`PublishReadyToRun=true`) |
| Blob trigger tres lent | Polling par defaut | Passer sur **Event Grid Blob trigger** |
| SB trigger retry infini | Pas de DLQ configure | `maxDeliveryCount` + DLQ handler |
| Fonction ne demarre plus apres deploy | Version .NET / worker mismatch | Aligner runtime version dans app settings |
| `AzureWebJobsStorage` connection string en dur | Anti-pattern securite | Passer en MI avec `__accountName` |
| Timer overlap | Fonction plus longue que l'interval | `singleton` ou lock explicite |

## 9. Bonnes pratiques
- **Flex Consumption** par defaut en prod.
- Isolated worker + .NET 9.
- Managed Identity partout, aucune connection string.
- Application Insights branche + sampling raisonnable.
- Idempotence des handlers (SB peut redeliver).
- Timer avec `singleton` si non concurrent.
- ReadyToRun pour reduire cold start.
- Un Function App par domaine metier (pas 200 fonctions dans un seul).

## 10. Exercices
1. Cree une Function HTTP + Timer + Service Bus trigger en isolated .NET 9.
2. Deploie en Flex Consumption avec Managed Identity uniquement.
3. Ajoute un binding output Blob + un binding output Cosmos.
4. Simule un poison message: fais planter le handler, verifie la DLQ.
5. Bonus: passe le Blob trigger sur Event Grid et mesure la baisse de latence.








