# Managed Identity

## Ce que tu vas apprendre
- La difference entre **System-Assigned** et **User-Assigned** Managed Identity.
- Comment un workload Azure (App Service, Function App, AKS, VM) recupere un token Entra ID **sans secret**.
- Comment coder ca en C# avec `DefaultAzureCredential` (le meme code marche en local et en prod).
- Comment donner les droits (RBAC) a la MI sur Key Vault, Storage, SQL, Service Bus.
- Les erreurs classiques qui font perdre 2h en prod.

## 1. Le probleme que ca resout
Sans Managed Identity, ton code doit stocker **un secret** (connection string, cle, mot de passe) pour parler a une ressource Azure. Ce secret finit dans:
- une variable d'environnement,
- un `appsettings.json`,
- un fichier `.env` versionne par erreur,
- un pipeline mal configure.

C'est la premiere cause de fuite en prod. Managed Identity supprime le secret: c'est **Azure lui-meme** qui prouve l'identite du workload.

## 2. Schema du flux
```text
+---------------------+     1. Demande token     +---------------------+
|  Ton API (App Svc)  | -----------------------> |  IMDS local (169.254.169.254) |
|  ou Function App    |                          |  Endpoint metadata Azure     |
+---------------------+                          +---------------------+
          ^                                                  |
          |                                                  | 2. Azure verifie
          |                                                  |    l'identite du host
          |                                                  v
          |                                        +---------------------+
          |                                        |     Entra ID        |
          |                                        |  emet un JWT signe  |
          |                                        +---------------------+
          |                                                  |
          | 4. Utilise le token                             | 3. Retour token
          |    en Bearer                                    v
+---------------------+                          +---------------------+
| Key Vault / Storage | <--- 5. Autorise si -----|   Token Bearer      |
| Azure SQL / SB      |     RoleAssignment OK    |   aud=<resource>    |
+---------------------+                          +---------------------+
```

## 3. System-Assigned vs User-Assigned

| Critere | System-Assigned | User-Assigned |
|---|---|---|
| Cycle de vie | Lie a la ressource (App Service, VM...) | Ressource Azure independante |
| Nombre par workload | 1 | N |
| Partage entre workloads | Non | Oui (plusieurs App Services peuvent l'utiliser) |
| Quand l'utiliser | Workload unique, jetable | Plusieurs workloads qui partagent les memes droits (ex: une App Svc + un Job qui lisent le meme Key Vault) |

Regle simple: **User-Assigned par defaut en entreprise** (les RoleAssignments survivent si tu recrees l'App Service).

## 4. Le code C# (le meme partout)

`DefaultAzureCredential` essaie plusieurs sources dans l'ordre: variables d'env, Managed Identity, Azure CLI, Visual Studio. C'est ce qui te permet **d'avoir le meme code en local et en prod**.

Nuget:
```
dotnet add package Azure.Identity
dotnet add package Azure.Security.KeyVault.Secrets
dotnet add package Azure.Storage.Blobs
```

### 4.1 Lire un secret Key Vault depuis une API ASP.NET Core

```csharp
using Azure.Identity;
using Azure.Security.KeyVault.Secrets;

var builder = WebApplication.CreateBuilder(args);

// Une seule ligne : lit KEYVAULT_URI et injecte SecretClient
var kvUri = new Uri(builder.Configuration["KeyVault:Uri"]!);
builder.Services.AddSingleton(new SecretClient(kvUri, new DefaultAzureCredential()));

var app = builder.Build();

app.MapGet("/db-password", async (SecretClient kv) =>
{
    KeyVaultSecret secret = await kv.GetSecretAsync("SqlAdminPassword");
    return Results.Ok(new { value = secret.Value });
});

app.Run();
```

En local: `az login` suffit, `DefaultAzureCredential` utilise ton identite dev.
En prod (App Service avec System-Assigned MI activee): rien a changer, le meme code marche.

### 4.2 Function App qui ecrit dans un Storage Blob avec sa Managed Identity

```csharp
using Azure.Identity;
using Azure.Storage.Blobs;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Hosting;

var host = new HostBuilder()
    .ConfigureFunctionsWorkerDefaults()
    .ConfigureServices(services =>
    {
        var accountUri = new Uri(Environment.GetEnvironmentVariable("BLOB_ACCOUNT_URI")!);
        services.AddSingleton(new BlobServiceClient(accountUri, new DefaultAzureCredential()));
    })
    .Build();

await host.RunAsync();
```

La Function:
```csharp
public class UploadFunction
{
    private readonly BlobServiceClient _blob;
    public UploadFunction(BlobServiceClient blob) => _blob = blob;

    [Function("Upload")]
    public async Task Run([TimerTrigger("0 */5 * * * *")] TimerInfo timer)
    {
        var container = _blob.GetBlobContainerClient("reports");
        await container.CreateIfNotExistsAsync();
        var blob = container.GetBlobClient($"report-{DateTime.UtcNow:yyyyMMddHHmm}.json");
        await blob.UploadAsync(BinaryData.FromString("{ \"ok\": true }"), overwrite: true);
    }
}
```

Aucune connection string. Aucune `AccountKey`. Le Storage n'accepte plus que Entra ID.

### 4.3 Cas User-Assigned (2 workloads, meme identite)

```csharp
var credential = new DefaultAzureCredential(new DefaultAzureCredentialOptions
{
    ManagedIdentityClientId = Environment.GetEnvironmentVariable("AZURE_CLIENT_ID")
});
var kv = new SecretClient(kvUri, credential);
```

`AZURE_CLIENT_ID` = le client id de la User-Assigned MI. On l'injecte en app setting.

## 5. Donner les droits (RBAC)

Le token seul ne suffit pas: il faut un **Role Assignment** sur la ressource cible.

Correspondance role / service (les indispensables):

| Ressource | Role a donner a la MI |
|---|---|
| Key Vault (secrets) | `Key Vault Secrets User` |
| Storage Blob | `Storage Blob Data Contributor` (ou Reader) |
| Storage Queue | `Storage Queue Data Contributor` |
| Azure SQL | Contained user + role SQL (ex: `db_datareader`) |
| Service Bus | `Azure Service Bus Data Sender` / `Receiver` |
| Cosmos DB | `Cosmos DB Built-in Data Contributor` |
| ACR (pull image) | `AcrPull` |

### CLI: assigner en 2 lignes
```bash
# Recupere le principalId de la System-Assigned MI de l'App Service
PRINCIPAL_ID=$(az webapp identity show -g rg-app -n app-api --query principalId -o tsv)

# Donne le droit sur un Key Vault
az role assignment create \
  --assignee-object-id $PRINCIPAL_ID \
  --assignee-principal-type ServicePrincipal \
  --role "Key Vault Secrets User" \
  --scope $(az keyvault show -n kv-prod --query id -o tsv)
```

### Terraform
```hcl
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-app-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
}

resource "azurerm_linux_web_app" "api" {
  name                = "app-api-prod"
  # ...
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }
  app_settings = {
    AZURE_CLIENT_ID = azurerm_user_assigned_identity.app.client_id
    KEYVAULT_URI    = azurerm_key_vault.kv.vault_uri
  }
}

resource "azurerm_role_assignment" "kv" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}
```

### Bicep
```bicep
resource id 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-app-prod'
  location: location
}

resource kvRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: kv
  name: guid(kv.id, id.id, 'kvsu')
  properties: {
    principalId: id.properties.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '4633458b-17de-408a-b874-0445c86b69e6' // Key Vault Secrets User
    )
  }
}
```

## 6. Cas d'usage reels
1. **API .NET sur App Service** qui lit ses secrets dans Key Vault -> System-Assigned + role `Key Vault Secrets User`.
2. **Function App timer** qui ecrit dans un Storage -> User-Assigned partagee avec l'API.
3. **Pod dans AKS** qui parle a Azure SQL -> **Workload Identity** (federation OIDC) + role SQL.
4. **Pipeline GitHub Actions** qui deploie sans secret -> **OIDC federation** vers un User-Assigned MI (voir chap. 25).
5. **VM Windows** qui pull une image ACR -> System-Assigned + `AcrPull`.

## 7. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `ManagedIdentityCredential authentication failed` | MI pas activee ou pas encore propagee | Activer, attendre 2-3 min, redemarrer l'App Service |
| `403 Forbidden` sur Key Vault avec MI activee | Role assignment manquant ou modele acces = **Vault access policy** au lieu de **RBAC** | Verifier `Access configuration` = RBAC + assigner `Key Vault Secrets User` |
| Marche en local, casse en prod | Local utilise `az login`, prod utilise MI: si role manquant sur MI, ca casse | Toujours tester avec un compte qui a les memes droits que la MI |
| `DefaultAzureCredential` prend 30s au demarrage | Il essaie toutes les sources | En prod, forcer: `new ManagedIdentityCredential()` ou `ExcludeXxxCredential = true` |
| User-Assigned mais token de la mauvaise identite | 2 MI attachees, pas de `ManagedIdentityClientId` | Injecter `AZURE_CLIENT_ID` et le passer aux options |
| Recreer l'App Service casse tous les RBAC | System-Assigned: nouveau principalId a chaque recreation | Passer en User-Assigned |

## 8. Bonnes pratiques
- **User-Assigned par defaut** en prod (RBAC survit).
- **Un role par besoin**, pas de `Contributor` sur tout le RG.
- Scope RBAC **au niveau de la ressource**, pas de la subscription.
- Utiliser `DefaultAzureCredential` en dev, `ManagedIdentityCredential` **explicite** en prod (plus rapide, moins d'erreurs de fallback).
- Nommer la MI comme la ressource: `id-<app>-<env>`.
- Journaliser le `clientId` utilise au demarrage pour diagnostiquer.

## 9. Exercices
1. Cree une App Service .NET, active System-Assigned MI, lis un secret Key Vault. Aucune connection string autorisee.
2. Refais l'exercice avec une User-Assigned MI et une Function App qui partage la meme identite.
3. Deploie le tout en Terraform (identity + role assignment + app settings).
4. Casse volontairement: enleve le role assignment. Observe le `403`. Rajoute-le. Verifie le delai de propagation.
5. Bonus: fais un GitHub Actions qui deploie via OIDC vers une User-Assigned MI (pas de secret dans les GH secrets).








