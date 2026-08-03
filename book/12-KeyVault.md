# Key Vault

## Ce que tu vas apprendre
- La difference entre **Secrets**, **Keys**, **Certificates**.
- Les **2 modeles d'acces**: RBAC (recommande) vs Access Policies (legacy).
- Comment lire des secrets depuis une API .NET avec **Managed Identity** (pas de secret dans le code).
- **Rotation**, versioning, soft-delete, purge protection.
- Reference **Key Vault dans App Service settings** (`@Microsoft.KeyVault(...)`).

## 1. A quoi ca sert
Key Vault = coffre-fort managed pour:
- **Secrets** (strings): connection strings, API keys, mots de passe.
- **Keys** (asymetriques): signing, encryption (crypto).
- **Certificates**: X.509 avec renouvellement automatique (Let's Encrypt, DigiCert...).

Regle: **jamais** de secret dans `appsettings.json`, `.env`, variables d'env en clair, ou dans le code source.

## 2. Schema
```text
+---------------------+        +---------------------+
| App Service / Func  |------->|     Key Vault       |
| Managed Identity    | token  |  kv-prod.vault...   |
+---------------------+        +---------------------+
                                        |
                                        v
                        +----------------------------------+
                        |  Secrets: sql-conn, sendgrid-key |
                        |  Keys:    encrypt-orders         |
                        |  Certs:   *.contoso.com          |
                        +----------------------------------+
                                        |
                                        v
                              +---------------------+
                              |   Audit -> Monitor  |
                              |   RBAC -> Entra ID  |
                              +---------------------+
```

## 3. Modeles d'acces

| Modele | Description | Recommandation |
|---|---|---|
| **RBAC** (Azure role-based) | Roles Azure standards, scope au vault ou au secret | **Utiliser** |
| **Vault Access Policy** (legacy) | Policies specifiques KV, moins granulaire | Migrer |

Roles RBAC importants:
- `Key Vault Administrator` -> tout (a n'utiliser qu'en cas exceptionnel)
- `Key Vault Secrets Officer` -> gerer les secrets (CRUD)
- `Key Vault Secrets User` -> **lire** un secret (le role type d'une app)
- `Key Vault Certificates Officer` / `User`
- `Key Vault Crypto Officer` / `User`

## 4. Lire un secret depuis .NET

```
dotnet add package Azure.Identity
dotnet add package Azure.Security.KeyVault.Secrets
```

```csharp
using Azure.Identity;
using Azure.Security.KeyVault.Secrets;

var kv = new SecretClient(
    vaultUri: new Uri("https://kv-prod.vault.azure.net/"),
    credential: new DefaultAzureCredential());

KeyVaultSecret s = await kv.GetSecretAsync("SqlConnectionString");
string connectionString = s.Value;
```

Prerequis: la MI de l'App Service a le role `Key Vault Secrets User` sur `kv-prod`.

## 5. Charger tous les secrets comme Configuration ASP.NET Core

```csharp
using Azure.Identity;

var builder = WebApplication.CreateBuilder(args);

builder.Configuration.AddAzureKeyVault(
    new Uri(builder.Configuration["KeyVault:Uri"]!),
    new DefaultAzureCredential());

var app = builder.Build();
// builder.Configuration["SqlConnectionString"] est charge depuis Key Vault
```

Convention: un secret `Sql--ConnectionString` dans KV devient `Sql:ConnectionString` dans .NET (double tiret -> deux-points).

## 6. Reference Key Vault dans App Service (sans code)

Tu peux binder un app setting directement sur un secret:

App setting `SqlConnectionString` =
```
@Microsoft.KeyVault(SecretUri=https://kv-prod.vault.azure.net/secrets/SqlConnectionString/)
```

App Service resout la reference au demarrage avec **sa Managed Identity**. Ton code lit juste `Environment.GetEnvironmentVariable("SqlConnectionString")`. Zero couplage au SDK.

Prerequis: MI de l'App Service + role `Key Vault Secrets User` sur le vault.

## 7. Terraform (KV + secret + role)
```hcl
resource "azurerm_key_vault" "kv" {
  name                       = "kv-app-prod"
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = azurerm_resource_group.rg.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  enable_rbac_authorization  = true
  purge_protection_enabled   = true
  soft_delete_retention_days = 90
}

resource "azurerm_key_vault_secret" "sql" {
  name         = "SqlConnectionString"
  value        = var.sql_connection_string
  key_vault_id = azurerm_key_vault.kv.id
}

resource "azurerm_role_assignment" "app_reads_kv" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}
```

## 8. Bicep
```bicep
resource kv 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: 'kv-app-prod'
  location: location
  properties: {
    tenantId: tenant().tenantId
    sku: { family: 'A', name: 'standard' }
    enableRbacAuthorization: true
    enablePurgeProtection: true
    softDeleteRetentionInDays: 90
  }
}
```

## 9. Versioning, rotation, soft-delete

- Chaque write cree une **nouvelle version** du secret. L'ancienne reste accessible.
- URI avec version: `https://kv-prod.vault.azure.net/secrets/SqlConnectionString/abc123`
- URI sans version: renvoie la derniere -> **utiliser en app**.
- **Soft-delete** (obligatoire): un secret supprime reste 90j recuperable.
- **Purge protection**: empeche meme un admin de purger avant la fin de retention.
- **Rotation**: automatisable via Event Grid + Function (`Microsoft.KeyVault.SecretNearExpiry`).

## 10. Cas d'usage reels
1. **API .NET** qui lit sa connection string SQL -> `@Microsoft.KeyVault(...)` en app setting.
2. **Function App** qui a besoin d'une cle SendGrid -> KV reference.
3. **AKS** qui monte des secrets via **CSI Secrets Store driver** avec Workload Identity.
4. **Signature de tokens** custom: cle asymetrique dans KV, signature via `KeyClient.SignAsync`.
5. **Certificats TLS** auto-renouveles pour App Gateway / Front Door.

## 11. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `Forbidden` en lecture avec MI activee | Vault en mode Access Policies au lieu de RBAC | Passer en RBAC + role `Key Vault Secrets User` |
| Reference `@Microsoft.KeyVault(...)` reste litterale dans l'app setting | MI pas activee ou role manquant | Verifier MI + role, redemarrer App Service |
| KV inaccessible depuis un VNet | Firewall active sans exception | Ajouter Private Endpoint ou `Allow trusted Microsoft services` |
| `Vault name already taken` | Nom global unique, meme apres suppression (soft-delete) | Changer de nom ou attendre purge |
| Rotation casse l'app | Client cache l'ancienne valeur | Recycler l'app apres rotation, ou reference sans version |

## 12. Bonnes pratiques
- **RBAC only**, jamais Access Policies pour un nouveau vault.
- Purge protection **activee** en prod.
- Un vault par environnement + par domaine sensible (`kv-app-prod`, `kv-tls-prod`).
- Reference KV via `@Microsoft.KeyVault(...)` en App Service quand possible (moins de code).
- Log tous les acces avec Diagnostic Settings -> Log Analytics.
- Alerter sur `SecretNearExpiry` et `SecretExpired`.
- Ne **jamais** mettre un secret en clair dans Terraform state -> generer aleatoirement et lire depuis KV.

## 13. Exercices
1. Cree un KV en RBAC + purge protection. Stocke une connection string SQL.
2. Deploie une API .NET qui lit ce secret via `@Microsoft.KeyVault(...)`.
3. Ajoute la MI + role `Key Vault Secrets User`.
4. Fais une rotation du secret. Verifie que l'app prend la nouvelle valeur au restart.
5. Bonus: configure Event Grid + une Function qui alerte sur Teams quand un secret est proche de l'expiration.








