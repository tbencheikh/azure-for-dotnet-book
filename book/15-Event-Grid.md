# Event Grid

## Ce que tu vas apprendre
- La difference entre **Event Grid**, **Event Hubs** et **Service Bus**.
- Le modele Event Grid: **Topics System / Custom / Domain / Namespace (MQTT/Pull)**.
- Comment reagir a des **evenements Azure** (Blob created, Resource created, Key Vault secret expiring).
- Ecrire un **event handler** en Function App.
- Publier ses propres evenements CloudEvents.

## 1. Quand utiliser quoi

| Service | Modele | Cas |
|---|---|---|
| **Event Grid** | Push, event notifications legeres (<64KB), fan-out massif, retry | Reagir a des evenements Azure ou custom |
| **Event Hubs** | Streaming, log/telemetry haut volume | Millions events/s (IoT, logs) |
| **Service Bus** | Messaging fiable, transactions, sessions | Commandes metier, workflows |

Regle simple:
- "Il s'est passe quelque chose, previens X" -> **Event Grid**.
- "Voici une commande a executer" -> **Service Bus**.
- "Voici un flux continu de donnees" -> **Event Hubs**.

## 2. Concepts

```text
+---------------- Source ---------------+
|  Storage / Key Vault / Custom Topic   |
+---------------------------------------+
                  |
                  v
+---------------- Event Grid Topic ---------------+
|  Filtrage (subject, event type, advanced)       |
+-------------------------------------------------+
        |            |            |
        v            v            v
+---------+  +---------+  +---------+
|  Func   |  |  SB     |  | Webhook |
+---------+  +---------+  +---------+
```

## 3. Types de topics

| Type | Description |
|---|---|
| **System Topic** | Auto pour ressources Azure (Storage, KV, Container Registry, Resource Group) |
| **Custom Topic** | Tu publies tes propres evenements (v1 EventGridSchema) |
| **Domain** | Multi-tenant: N topics logiques dans une resource unique |
| **Namespace** | Nouveau: supporte **MQTT**, **Pull delivery**, HTTP push, CloudEvents natif |

En 2026: prefere **Namespace + CloudEvents** pour custom.

## 4. Format CloudEvents

```json
{
  "specversion": "1.0",
  "type": "com.contoso.orders.placed.v1",
  "source": "/orders-service",
  "id": "d1a1c-42",
  "time": "2026-07-30T12:00:00Z",
  "subject": "orders/42",
  "datacontenttype": "application/json",
  "data": { "orderId": 42, "total": 99.99 }
}
```

## 5. Reagir a un event Storage Blob avec Function

Scenario: un blob est upload dans `uploads/`, on genere une thumbnail.

Function:
```csharp
[Function("OnBlobCreated")]
public async Task Run(
    [EventGridTrigger] CloudEvent evt,
    FunctionContext ctx)
{
    var log = ctx.GetLogger<OnBlobCreated>();
    var data = evt.Data!.ToObjectFromJson<StorageBlobCreatedData>();
    log.LogInformation("Blob {url}", data.Url);
    // download, resize, upload
}

record StorageBlobCreatedData(string Url, string ContentType, long ContentLength);
```

Terraform (system topic Storage -> Function):
```hcl
resource "azurerm_eventgrid_system_topic" "st" {
  name                   = "evgt-blob-uploads"
  resource_group_name    = azurerm_resource_group.rg.name
  location               = azurerm_resource_group.rg.location
  source_arm_resource_id = azurerm_storage_account.st.id
  topic_type             = "Microsoft.Storage.StorageAccounts"
}

resource "azurerm_eventgrid_system_topic_event_subscription" "sub" {
  name                = "sub-func-thumbnail"
  system_topic        = azurerm_eventgrid_system_topic.st.name
  resource_group_name = azurerm_resource_group.rg.name

  azure_function_endpoint {
    function_id = "${azurerm_function_app.thumb.id}/functions/OnBlobCreated"
  }

  included_event_types = ["Microsoft.Storage.BlobCreated"]

  subject_filter {
    subject_begins_with = "/blobServices/default/containers/uploads/"
  }

  retry_policy {
    max_delivery_attempts = 30
    event_time_to_live    = 1440   # 24h
  }

  dead_letter_identity {
    type = "SystemAssigned"
  }
}
```

## 6. Publier ses propres evenements (Custom Topic)

C#:
```csharp
using Azure.Identity;
using Azure.Messaging.EventGrid;

var pub = new EventGridPublisherClient(
    new Uri("https://evgt-orders.francecentral-1.eventgrid.azure.net/api/events"),
    new DefaultAzureCredential()); // MI avec role "EventGrid Data Sender"

var evt = new CloudEvent(
    source: "/orders-service",
    type: "com.contoso.orders.placed.v1",
    jsonSerializableData: new { orderId = 42, total = 99.99 });

await pub.SendEventAsync(evt);
```

## 7. Filtrage avance

Exemple: ne prendre que les evenements ou `data.total > 100`.
```json
{
  "advancedFilters": [
    { "operatorType": "NumberGreaterThan", "key": "data.total", "value": 100 }
  ]
}
```

## 8. Cas d'usage reels
1. **Blob upload -> Function thumbnail** (event-driven, pas de polling).
2. **KV secret near expiry -> alert Teams**.
3. **Resource created -> tag automatique** (governance).
4. **Order placed (custom topic) -> N subscribers** (inventory, billing, email).
5. **AKS pod OOMKilled -> Sentinel alert** via Event Grid + Function.

## 9. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Function pas appelee | Webhook validation echoue | Utiliser EventGridTrigger (auto handshake) |
| Duplicate events | Retry = at-least-once | Idempotence handler |
| Events perdus | Dead letter pas configure | Ajouter DLQ storage + monitoring |
| Subject filter ne matche pas | Case-sensitive | Verifier begin/end paths |
| Trop d'evenements irrelevants | Pas de filter | Ajouter `included_event_types` + advanced filters |

## 10. Bonnes pratiques
- **Idempotence** cote handler (retry = at-least-once).
- **Dead letter** obligatoire en prod.
- Filtrage cote subscription, pas cote handler.
- **CloudEvents** pour tout custom (standard interoperable).
- Monitoring sur `DeliveryFailed` metrics.
- MI + role `EventGrid Data Sender` cote publisher.

## 11. Exercices
1. Cree un system topic sur ton Storage. Route vers une Function qui log les blobs uploaded.
2. Cree un custom topic, publie un CloudEvent depuis une API .NET (MI).
3. Ajoute 2 subscriptions avec filtres differents sur le meme topic.
4. Casse volontairement le handler et verifie le DLQ Storage.
5. Bonus: reagis a `Microsoft.KeyVault.SecretNearExpiry` et poste un message Teams via webhook.








