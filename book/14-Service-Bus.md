# Azure Service Bus

## Ce que tu vas apprendre
- La difference entre **Queue** (1 -> 1) et **Topic + Subscription** (1 -> N).
- **Sessions**, **DLQ**, **duplicate detection**, **scheduled messages**.
- Les 3 SKUs: **Basic**, **Standard**, **Premium** (VNet, gros throughput).
- Coder un **producer** et un **consumer** C# avec Managed Identity.
- Idempotence et **poison messages**.

## 1. Vue d'ensemble

```text
+----------+                        +-------- Queue (orders) --------+
| Producer | ---(send message)---->|                                 |---(receive)---> Consumer
+----------+                        +---------------------------------+

+----------+                        +-------- Topic (events) --------+
| Producer | ---(publish)--------->|                                 |
+----------+                        +---------------------------------+
                                          |          |          |
                                          v          v          v
                                   +----- Subscriptions (filters) -----+
                                   | inventory | billing | analytics    |
                                   +----------------------------------- +
```

## 2. Queue vs Topic

| Feature | Queue | Topic + Subscription |
|---|---|---|
| Modele | Point-to-point | Publish-subscribe |
| Consommateurs | 1 receiver (competing) | N subscriptions independantes |
| Filtrage | Non | SQL/Correlation filter |
| Cas | Job distribue | Event fan-out |

## 3. SKUs

| SKU | Msg size | Sessions | Topics | VNet | Cas |
|---|---|---|---|---|---|
| **Basic** | 256KB | Non | Non | Non | Queues simples |
| **Standard** | 256KB | Oui | Oui | Non | Prod standard |
| **Premium** | 100MB | Oui | Oui | **Oui (Private Endpoint)** | Prod entreprise, isolation |

Regle: prod entreprise = **Premium**.

## 4. Features cles

- **DLQ** (Dead Letter Queue): auto pour messages qui echouent `MaxDeliveryCount` fois.
- **Sessions**: garantie l'ordre FIFO par cle de session (`SessionId`).
- **Duplicate detection**: bloque les doublons sur une fenetre de temps (`MessageId`).
- **Scheduled messages**: delivrer un message dans le futur.
- **Auto-forwarding**: forward automatique d'une entity a une autre.
- **Transactions**: envoyer + consommer + envoyer dans une meme transaction.

## 5. Code C# (Azure.Messaging.ServiceBus)

Nuget:
```
dotnet add package Azure.Messaging.ServiceBus
dotnet add package Azure.Identity
```

### 5.1 Producer avec Managed Identity
```csharp
using Azure.Identity;
using Azure.Messaging.ServiceBus;

var client = new ServiceBusClient(
    fullyQualifiedNamespace: "sb-orders-prod.servicebus.windows.net",
    credential: new DefaultAzureCredential());

var sender = client.CreateSender("orders");

var msg = new ServiceBusMessage(BinaryData.FromObjectAsJson(new
{
    orderId = Guid.NewGuid(),
    total = 42.50m
}))
{
    MessageId = "order-42",          // duplicate detection
    ContentType = "application/json",
    SessionId  = "customer-123"       // FIFO garantie par customer
};

await sender.SendMessageAsync(msg);
```

### 5.2 Consumer avec retry + DLQ manuel
```csharp
var processor = client.CreateProcessor("orders", new ServiceBusProcessorOptions
{
    MaxConcurrentCalls = 8,
    AutoCompleteMessages = false
});

processor.ProcessMessageAsync += async args =>
{
    try
    {
        var order = args.Message.Body.ToObjectFromJson<OrderMsg>();
        await Handle(order);
        await args.CompleteMessageAsync(args.Message);
    }
    catch (BusinessException ex) // erreur metier -> dead-letter
    {
        await args.DeadLetterMessageAsync(args.Message, "invalid-order", ex.Message);
    }
    catch (Exception) // erreur transient -> laisse retry
    {
        await args.AbandonMessageAsync(args.Message);
    }
};

processor.ProcessErrorAsync += args =>
{
    Console.WriteLine(args.Exception);
    return Task.CompletedTask;
};

await processor.StartProcessingAsync();

record OrderMsg(Guid OrderId, decimal Total);
```

### 5.3 Consumer via Function App (le plus courant)
Voir chap. 10 — `[ServiceBusTrigger("orders", Connection = "ServiceBus")]`.

## 6. Terraform

```hcl
resource "azurerm_servicebus_namespace" "sb" {
  name                = "sb-orders-prod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "Premium"
  capacity            = 1
  local_auth_enabled  = false   # force Entra ID only
}

resource "azurerm_servicebus_queue" "orders" {
  name                                 = "orders"
  namespace_id                         = azurerm_servicebus_namespace.sb.id
  max_delivery_count                   = 10
  requires_duplicate_detection         = true
  duplicate_detection_history_time_window = "PT10M"
  requires_session                     = true
  dead_lettering_on_message_expiration = true
  lock_duration                        = "PT1M"
}

resource "azurerm_role_assignment" "app_sb" {
  scope                = azurerm_servicebus_queue.orders.id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

resource "azurerm_role_assignment" "worker_sb" {
  scope                = azurerm_servicebus_queue.orders.id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = azurerm_user_assigned_identity.worker.principal_id
}
```

## 7. Poison messages / DLQ handler

```csharp
var dlqProcessor = client.CreateProcessor("orders", new ServiceBusProcessorOptions
{
    SubQueue = SubQueue.DeadLetter
});

dlqProcessor.ProcessMessageAsync += async args =>
{
    // log + alerte + eventuellement republish apres fix
    logger.LogWarning("DLQ msg: {reason} {desc} body={body}",
        args.Message.DeadLetterReason,
        args.Message.DeadLetterErrorDescription,
        args.Message.Body.ToString());

    await args.CompleteMessageAsync(args.Message);
};
```

## 8. Cas d'usage reels
1. **Order placed -> workers**: 1 queue, N workers competing.
2. **Order placed -> inventory + billing + analytics**: 1 topic + 3 subscriptions.
3. **FIFO par client**: sessions, `SessionId = customerId`.
4. **Deduplication d'un webhook**: `MessageId = webhookEventId` + duplicate detection.
5. **Reminder**: scheduled messages a T+24h.

## 9. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Messages traites 2x | Handler pas idempotent | Cle idempotence (DB) + `MessageId` |
| DLQ qui grossit | Bug metier | Alertes + handler DLQ + fix code |
| Ordre casse | Pas de session | `SessionId` + `RequiresSession` |
| Throttling | Basic/Standard limit reached | Premium ou reduire debit |
| `Unauthorized` | Role manquant | `Data Sender` / `Data Receiver` scope entity |
| Message perdu apres `Complete` | Ok c'est normal, mais faut idempotence downstream | Outbox pattern |

## 10. Bonnes pratiques
- **Premium** en prod entreprise + Private Endpoint.
- **local_auth_enabled = false** (Entra ID only).
- Idempotence obligatoire cote handler.
- `MaxDeliveryCount` raisonnable (5-10).
- Alertes sur `ActiveMessages`, `DeadLetteredMessages`.
- Sessions si ordre requis, sinon eviter (impact scale).
- Un topic par domaine, pas 1 topic geant.

## 11. Exercices
1. Cree un namespace SB Standard + queue `orders` en Terraform.
2. Ecris un producer et un consumer C# en MI (aucune connection string).
3. Fais planter le consumer volontairement 3x sur un message. Verifie qu'il arrive en DLQ.
4. Ajoute duplicate detection, envoie 2x le meme `MessageId`, verifie qu'il n'y a qu'un seul msg.
5. Bonus: passe en Premium + Private Endpoint + Function App consumer.








