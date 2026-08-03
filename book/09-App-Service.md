# App Service

## Ce que tu vas apprendre
- La difference entre **App Service Plan**, **App Service**, **Slots**.
- Les **SKUs** (F1, B1, S1, P1v3, I1v2) et quand les choisir.
- Comment deployer une **API ASP.NET Core** avec zero downtime.
- **VNet integration**, **Private Endpoint**, custom domain + TLS.
- App Service Authentication (**Easy Auth**) vs `Microsoft.Identity.Web`.

## 1. Modele mental

```text
+-------------------- App Service Plan (compute) ----------------------+
|  SKU: P1v3 (2 vCPU, 8GB), region: France Central                    |
|                                                                      |
|   +----------- App Service -----------+   +--- App Service ---+     |
|   |  api-orders (dotnet 9)            |   |  api-catalog      |     |
|   |                                    |   |                    |     |
|   |  Slots: production, staging        |   |  Slots: prod       |     |
|   +------------------------------------+   +--------------------+     |
+----------------------------------------------------------------------+
```

- **App Service Plan** = machine(s) qui heberge(nt) tes apps. Tu payes le plan.
- **App Service** = ton app (API, web, worker). Plusieurs apps peuvent partager le plan.
- **Deployment Slots** = environnements paralleles (`staging`, `blue/green`) avec swap atomique.

## 2. SKUs a connaitre

| SKU | Usage | Notes |
|---|---|---|
| **F1 / D1** | Demo / test | Pas de custom domain, pas de scale, 60 min CPU/j |
| **B1-B3** | Dev / small prod | Custom domain OK, pas de slots, pas d'autoscale |
| **S1-S3** | Prod moyenne | Slots (5), autoscale, backup |
| **P1v3-P3v3** | Prod moderne | Reserved memory, meilleur ratio prix/perf, VNet integration native |
| **P0v3** | Prod small | Nouveau, moins cher que P1v3 |
| **I1v2-I3v2** | Isole | App Service Environment (ASE), reseau prive complet |

Regle: prod = **P1v3 minimum**. Dev = B1. Ne pas rester en S1 en 2026 (P1v3 est plus perf pour le meme prix).

## 3. Deployer une API ASP.NET Core

### 3.1 En zip (rapide)
```bash
dotnet publish -c Release -o ./publish
cd publish && zip -r ../app.zip .
az webapp deploy \
  --resource-group rg-app-prod \
  --name api-orders-prod \
  --src-path ../app.zip \
  --type zip
```

### 3.2 Slot swap (zero downtime)
```bash
az webapp deploy -g rg-app-prod -n api-orders-prod --slot staging --src-path app.zip --type zip
curl https://api-orders-prod-staging.azurewebsites.net/health
az webapp deployment slot swap -g rg-app-prod -n api-orders-prod --slot staging --target-slot production
```

Le swap echange les slots ET redirige le trafic. Si probleme, tu re-swap en 5 secondes.

### 3.3 App settings vs slot-specific
- App setting **normal**: change lors du swap.
- App setting **slot-specific** (checkbox "Deployment slot setting"): **reste** sur le slot.

Cas typique: `ASPNETCORE_ENVIRONMENT` = slot-specific (`Staging` sur staging, `Production` sur prod).

## 4. Auth: Easy Auth vs Microsoft.Identity.Web

| Option | Comment | Quand |
|---|---|---|
| **Easy Auth** | Cochez dans le portail, provider Entra ID | Rapide, pas de code |
| **Microsoft.Identity.Web** | Code C# (chap. 33) | Controle fin, custom claims, multi-scope |

Easy Auth injecte les claims dans `X-MS-CLIENT-PRINCIPAL` header.

## 5. VNet integration + Private Endpoint

| Feature | Sens | Cas |
|---|---|---|
| **VNet integration** | App Service **sort** vers un VNet (outbound) | Parler a SQL/KV/Storage en Private Endpoint |
| **Private Endpoint** sur l'App Service | App Service **entre** depuis un VNet (inbound) | Rendre l'app non publique |

Architecture prod type:
```text
Internet -> Front Door -> Private Endpoint App Service (inbound)
                                     |
                                     v VNet integration (outbound)
                              SQL / KV / Storage (Private Endpoints)
```

## 6. Terraform (App Service + Plan + slot + MI)

```hcl
resource "azurerm_service_plan" "plan" {
  name                = "asp-app-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  os_type             = "Linux"
  sku_name            = "P1v3"
}

resource "azurerm_linux_web_app" "api" {
  name                = "api-orders-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  service_plan_id     = azurerm_service_plan.plan.id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  site_config {
    application_stack { dotnet_version = "9.0" }
    always_on           = true
    http2_enabled       = true
    minimum_tls_version = "1.2"
    health_check_path   = "/health"
  }

  app_settings = {
    ASPNETCORE_ENVIRONMENT = "Production"
    KEYVAULT_URI           = azurerm_key_vault.kv.vault_uri
    AZURE_CLIENT_ID        = azurerm_user_assigned_identity.app.client_id
    SqlConnectionString    = "@Microsoft.KeyVault(SecretUri=${azurerm_key_vault_secret.sql.id})"
  }
}

resource "azurerm_linux_web_app_slot" "staging" {
  name           = "staging"
  app_service_id = azurerm_linux_web_app.api.id
  site_config { always_on = true }
}
```

## 7. Health check + Autoscale

```csharp
builder.Services.AddHealthChecks()
    .AddSqlServer(builder.Configuration["SqlConnectionString"]!)
    .AddAzureKeyVault(new Uri(builder.Configuration["KeyVault:Uri"]!), new DefaultAzureCredential(), _ => { });

app.MapHealthChecks("/health");
```

Autoscale P1v3+:
- Scale out sur CPU > 70% pendant 5 min.
- Scale in sur CPU < 30% pendant 15 min (plus lent que scale out).
- Min 2 instances en prod (HA).

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Cold start lent | Runtime .NET pas encore chauffe | `Always On = true`, warmup avant swap |
| Quota depasse en F1 | Free tier limite CPU | Passer B1+ |
| `500` apres swap | Slot-specific settings mal coches | Verifier chaque setting |
| MI KO | Pas activee ou role manquant | Activer + role assignment |
| Impossible de joindre SQL prive | VNet integration manquante | Activer + subnet dedie /27 min |
| CORS bloque le SPA | Portail CORS + code CORS en meme temps | Un seul des deux |

## 9. Bonnes pratiques
- P1v3 min en prod, 2 instances min.
- Slots obligatoires: **jamais deployer directement en prod**.
- Always On + Health check + warmup.
- Managed Identity + Key Vault references.
- Logs -> Log Analytics + Application Insights.
- Custom domain + TLS avec Managed Certificate (gratuit).
- VNet integration + Private Endpoints pour tout PaaS backend.

## 10. Exercices
1. Deploie une API .NET en B1 avec `az webapp up`.
2. Passe en P1v3, ajoute un slot staging, deploie et swap.
3. Ajoute MI + KV reference + SQL avec connection string dans KV.
4. Active VNet integration, deplace SQL en Private Endpoint.
5. Bonus: mets Front Door devant + WAF + custom domain.








