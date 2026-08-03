# Azure Storage

## Ce que tu vas apprendre
- Les 4 services d'un Storage Account: **Blob, Queue, Table, File**.
- Les **types d'authentification**: connection string, SAS, **Entra ID (Managed Identity)** — et pourquoi tu dois utiliser le dernier.
- Les tiers **Hot / Cool / Cold / Archive** et le **lifecycle management**.
- Comment coder en C# (Blob upload/download, SAS, MI).
- Redundancy: **LRS / ZRS / GRS / RA-GRS**.

## 1. Vue d'ensemble

```text
+---------------- Storage Account (stprodapp001) ----------------+
|                                                                 |
|  +----------+  +----------+  +----------+  +----------+        |
|  |  Blob    |  |  Queue   |  |  Table   |  |  File    |        |
|  |  binaire |  |  msgs    |  |  NoSQL   |  |  SMB/NFS |        |
|  +----------+  +----------+  +----------+  +----------+        |
|                                                                 |
|  Redundancy: LRS / ZRS / GRS / RA-GRS                          |
|  Auth: SharedKey / SAS / Entra ID (RBAC)                       |
+-----------------------------------------------------------------+
```

## 2. Redundancy

| Sigle | Copies | Zones/Regions | Cas |
|---|---|---|---|
| **LRS** | 3 copies, meme datacenter | 1 zone | Dev, non critique |
| **ZRS** | 3 copies, 3 AZ | Region multi-AZ | Prod HA intra-region |
| **GRS** | LRS + async replique en region jumelle | 2 regions | DR |
| **RA-GRS** | GRS + region secondaire lisible | 2 regions | DR + read from secondary |
| **GZRS** | ZRS + async replique en region jumelle | 2 regions + AZ | Le combo prod |

Regle: **ZRS min en prod**, **GZRS** si DR requis.

## 3. Blob storage

Hierarchie: **Account -> Container -> Blob**.

Types de blob:
- **Block Blob**: fichiers, images, videos (le plus courant).
- **Append Blob**: logs (write append only).
- **Page Blob**: disques VHD.

### Access tiers

| Tier | Cout stockage | Cout acces | Duree min | Cas |
|---|---|---|---|---|
| **Hot** | Eleve | Faible | - | Acces frequent |
| **Cool** | Moyen | Moyen | 30 jours | Peu accede |
| **Cold** | Bas | Eleve | 90 jours | Rarement accede |
| **Archive** | Tres bas | Tres eleve, latence h | 180 jours | Archive legale |

Lifecycle rule exemple:
> "Deplace en Cool apres 30j, en Cold apres 180j, delete apres 7 ans."

## 4. Authentification

| Methode | Securite | Rotation | Verdict |
|---|---|---|---|
| **SharedKey** (connection string) | Cle admin totale | Manuelle | A eviter |
| **SAS** (Shared Access Signature) | Signature limitee dans le temps | Manuelle | OK pour partage temporaire |
| **User Delegation SAS** | SAS signee par une identite Entra ID | Rotation via key | Bon |
| **Entra ID + RBAC** | Token OAuth, MI | Auto (token) | **Standard** |

En prod: **Entra ID + Managed Identity**. Point.

## 5. Code C# (SDK v12+)

Nuget:
```
dotnet add package Azure.Storage.Blobs
dotnet add package Azure.Identity
```

### 5.1 Client avec Managed Identity
```csharp
using Azure.Identity;
using Azure.Storage.Blobs;

var accountUri = new Uri("https://stprodapp001.blob.core.windows.net/");
var blob = new BlobServiceClient(accountUri, new DefaultAzureCredential());
```

### 5.2 Upload / Download
```csharp
var container = blob.GetBlobContainerClient("images");
await container.CreateIfNotExistsAsync(publicAccessType: PublicAccessType.None);

var b = container.GetBlobClient("logo.png");
await using (var fs = File.OpenRead("logo.png"))
{
    await b.UploadAsync(fs, overwrite: true);
}

// Download
BlobDownloadResult res = await b.DownloadContentAsync();
byte[] bytes = res.Content.ToArray();
```

### 5.3 Generer une User Delegation SAS (partage temporaire securise)
```csharp
var userDelegationKey = await blob.GetUserDelegationKeyAsync(
    startsOn: DateTimeOffset.UtcNow,
    expiresOn: DateTimeOffset.UtcNow.AddHours(1));

var sasBuilder = new BlobSasBuilder
{
    BlobContainerName = "images",
    BlobName = "logo.png",
    Resource = "b",
    ExpiresOn = DateTimeOffset.UtcNow.AddHours(1)
};
sasBuilder.SetPermissions(BlobSasPermissions.Read);

var sasUri = new BlobUriBuilder(b.Uri)
{
    Sas = sasBuilder.ToSasQueryParameters(userDelegationKey, blob.AccountName)
}.ToUri();

Console.WriteLine(sasUri); // URL a partager, valide 1h
```

C'est signe par Entra ID (User Delegation), donc pas besoin de la cle admin.

## 6. Terraform

```hcl
resource "azurerm_storage_account" "st" {
  name                     = "stprodapp001"
  resource_group_name      = azurerm_resource_group.rg.name
  location                 = azurerm_resource_group.rg.location
  account_tier             = "Standard"
  account_replication_type = "ZRS"
  min_tls_version          = "TLS1_2"
  https_traffic_only_enabled  = true
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false  # force Entra ID only
  blob_properties {
    versioning_enabled = true
    delete_retention_policy { days = 30 }
  }
}

resource "azurerm_storage_container" "images" {
  name                  = "images"
  storage_account_name  = azurerm_storage_account.st.name
  container_access_type = "private"
}

resource "azurerm_role_assignment" "app_blob" {
  scope                = azurerm_storage_account.st.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}
```

Note: `shared_access_key_enabled = false` interdit la connection string. Force MI.

## 7. Queue Storage (message simple)

Cas: file d'attente basique, moins puissante que Service Bus mais moins chere.

```csharp
using Azure.Storage.Queues;
var queue = new QueueClient(new Uri("https://stprodapp001.queue.core.windows.net/orders"), new DefaultAzureCredential());
await queue.CreateIfNotExistsAsync();
await queue.SendMessageAsync("{\"id\":42}");
```

## 8. Table Storage / Cosmos DB Table API

Table = NoSQL clef/valeur. Utilise **Cosmos DB Table API** en prod (meilleur perf + global distribution).

## 9. File Storage (SMB / NFS)

Cas: partager un file share entre VMs / containers. Alternatives modernes: Azure Files avec Azure File Sync, ou **Azure NetApp Files** pour du HPC.

## 10. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `AuthorizationPermissionMismatch` | MI activee mais mauvais role | Donner `Storage Blob Data Contributor` (pas juste `Reader` sur le compte) |
| Public blob accidentel | `Allow Blob public access = true` + container en public | Desactiver au niveau compte |
| Latence en append | Trop de writes/s sur meme partition | Sharder par cle de partition |
| Prix Archive exploser | Read frequent | Verifier tier + lifecycle rules |
| SAS token qui traine | Partage sans expiration | Toujours mettre `ExpiresOn` court + logs |
| CORS blob refuse | Pas configure au niveau service | Ajouter regle CORS sur le service Blob |

## 11. Bonnes pratiques
- ZRS min en prod, GZRS si DR.
- **HTTPS only, TLS 1.2 min**.
- **Shared key disabled** en prod.
- **Managed Identity** partout, User Delegation SAS pour partage user.
- Blob versioning + soft delete + immutability sur data critiques.
- Diagnostic settings -> Log Analytics.
- **Private Endpoint** en prod pour eviter l'exposition publique.
- Lifecycle rules pour couts.
- Nommer les containers par domaine (`orders`, `invoices`), pas par tech.

## 12. Exercices
1. Cree un Storage ZRS, container `uploads`, sans shared key.
2. Ecris une API .NET qui upload un fichier via MI. Aucun secret.
3. Genere une User Delegation SAS de 15 min pour un download utilisateur.
4. Configure une lifecycle rule Hot -> Cool 30j -> Archive 180j.
5. Bonus: ajoute un Private Endpoint et fais que l'App Service y accede en VNet integration.








