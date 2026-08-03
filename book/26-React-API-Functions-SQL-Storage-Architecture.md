# Architecture: React + API .NET + Function App + SQL + Storage

## Ce que tu vas apprendre
Une architecture **complete, realiste** end-to-end pour une app web moderne sur Azure, et **comment tous les concepts vus dans les chapitres precedents s'assemblent**.

## 1. Vue d'ensemble

```text
                          Internet
                            |
                    +-------v--------+
                    |   Front Door   | (CDN + WAF + TLS + global)
                    +-------+--------+
                            |
           +----------------+----------------+
           v                                 v
   +-----------------+              +-------------------+
   | Static Web App  |              |  App Service      |
   |  (React SPA)    |              |  (API .NET 9)     |
   +-----------------+              +---------+---------+
                                              |
                                    VNet integration
                                              |
            +--------------------+------------+-------------+------------+
            v                    v                          v            v
   +--------+--------+  +--------+--------+       +---------+-------+  +--+------+
   |  Azure SQL      |  |  Key Vault      |       |  Service Bus    |  | Storage |
   |  (Private EP)   |  |  (Private EP)   |       |  (Premium)      |  |  (Blob) |
   +-----------------+  +-----------------+       +----------+------+  +--+------+
                                                             |            ^
                                                             v            |
                                                     +-------+-----+      |
                                                     | Function    |------+
                                                     |  App (Flex) |
                                                     +-------------+
                          Log Analytics + App Insights + Defender for Cloud
```

## 2. Flux user typique: "Passer une commande"

1. **User** ouvre `app.contoso.com` (Front Door -> Static Web App React).
2. React fait `POST /api/orders` -> Front Door -> App Service API.
3. API authentifie l'user (**Microsoft.Identity.Web**, JWT Entra ID).
4. API insere la commande dans **Azure SQL** (via **Managed Identity**).
5. API publie un message dans **Service Bus queue** `orders`.
6. **Function App** consomme le msg, genere une facture PDF, la depose dans **Storage Blob** `invoices/`.
7. Function envoie un email via SendGrid + met a jour SQL (`status=invoiced`).
8. React polle `/api/orders/{id}` pour le statut.

## 3. Composants et decisions

| Composant | Choix | Justification |
|---|---|---|
| **Front-end** | Static Web App | Hebergement gratuit React + Entra ID Easy Auth + auto-deploy GH Actions |
| **API** | App Service Linux P1v3 | Simple, slots swap, VNet integration |
| **Auth API** | Entra ID (chap. 33) | SSO natif, RBAC delegated |
| **DB** | Azure SQL Serverless GP_S | Auto-pause dev, HA prod |
| **Secrets** | Key Vault | MI + Private Endpoint |
| **Files** | Storage Blob ZRS | Cheap durable + lifecycle |
| **Async** | Service Bus Premium | Sessions, DLQ, VNet |
| **Worker** | Function App Flex | Scale to zero + VNet |
| **CDN + WAF** | Front Door Premium | Global, WAF OWASP, DDoS |
| **Networking** | Hub-Spoke + PE partout | Chap. 18 |
| **Monitoring** | App Insights + Log Analytics | Chap. 19 |
| **Deploy** | GH Actions + OIDC + Bicep/TF | Chap. 22/25 |

## 4. C# — l'endpoint POST /api/orders

```csharp
[ApiController]
[Route("api/orders")]
[Authorize("ApiScope")]
public class OrdersController : ControllerBase
{
    private readonly OrdersDb _db;
    private readonly ServiceBusSender _sender;

    public OrdersController(OrdersDb db, ServiceBusSender sender)
    {
        _db = db;
        _sender = sender;
    }

    public record CreateOrder(string Email, decimal Total);

    [HttpPost]
    public async Task<IActionResult> Create(CreateOrder input)
    {
        var userId = User.FindFirst("oid")!.Value;
        var order = new Order(Guid.NewGuid(), userId, input.Email, input.Total, "pending", DateTime.UtcNow);
        _db.Orders.Add(order);
        await _db.SaveChangesAsync();

        await _sender.SendMessageAsync(new ServiceBusMessage(BinaryData.FromObjectAsJson(order))
        {
            MessageId = order.Id.ToString(),
            SessionId = order.CustomerId
        });
        return Ok(new { order.Id });
    }
}
```

## 5. C# — la Function qui génère la facture

```csharp
public class InvoiceFunction
{
    private readonly BlobServiceClient _blob;
    private readonly OrdersDb _db;
    public InvoiceFunction(BlobServiceClient blob, OrdersDb db) { _blob = blob; _db = db; }

    [Function("GenerateInvoice")]
    public async Task Run(
        [ServiceBusTrigger("orders", Connection = "ServiceBus")] Order order,
        FunctionContext ctx)
    {
        var pdf = InvoicePdf.Render(order);
        var container = _blob.GetBlobContainerClient("invoices");
        await container.CreateIfNotExistsAsync();
        var b = container.GetBlobClient($"{order.Id}.pdf");
        await b.UploadAsync(BinaryData.FromBytes(pdf), overwrite: true);

        await _db.Orders.Where(o => o.Id == order.Id)
            .ExecuteUpdateAsync(s => s.SetProperty(o => o.Status, "invoiced"));
    }
}
```

Ni connection string, ni account key: tout en **Managed Identity + role assignments**.

## 6. Terraform — squelette

```hcl
module "vnet"     { source = "./modules/vnet" }
module "kv"       { source = "./modules/kv"       depends_on = [module.vnet] }
module "sql"      { source = "./modules/sql"      depends_on = [module.vnet] }
module "storage"  { source = "./modules/storage"  depends_on = [module.vnet] }
module "sb"       { source = "./modules/sb"       depends_on = [module.vnet] }
module "app"      { source = "./modules/app"      depends_on = [module.kv, module.sql, module.sb, module.storage] }
module "func"     { source = "./modules/func"     depends_on = [module.sb, module.storage, module.sql] }
module "frontdoor"{ source = "./modules/frontdoor" depends_on = [module.app] }
module "obs"      { source = "./modules/observability" }
```

## 7. Securite recap
- MFA + PIM + Conditional Access (chap. 20).
- MI partout, KV RBAC, KV references en App Service.
- Private Endpoints sur SQL/KV/Storage/SB.
- Front Door + WAF, App Service en Private Endpoint inbound.
- Sql: Entra ID authentication only.
- Storage: shared key disabled, TLS 1.2 min.

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Latence globale user | 1 region | Front Door + regions actives multiples |
| SQL DTU explosee | Requetes non tunees | Query Store + retry EF + indexes |
| Fonction lente au reveil | Consumption | Passer Flex |
| Secret dans app settings | Copier depuis KV manuellement | `@Microsoft.KeyVault(...)` |
| CORS bloque le SPA | Portail + code | Choisir un seul endroit |

## 9. Bonnes pratiques
- **Landing Zone** (chap. 29) avant les workloads.
- IaC + GitOps: rien a la main en prod.
- Health checks + probes partout.
- Observabilite des le sprint 1.
- Slots + swap zero downtime.

## 10. Exercices
1. Deploie l'infra complete en Terraform, un env `dev`.
2. Deploie React SWA + API + Function.
3. Fais un end-to-end: passer une commande -> facture dans Blob -> email.
4. Ajoute Front Door + WAF + Private Endpoints.
5. Bonus: dedouble en region jumelle avec Front Door en actif/actif.








