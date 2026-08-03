# Architectures avancees

## Ce que tu vas apprendre
- Patterns cloud: **CQRS + Event Sourcing**, **Saga**, **Outbox**, **Strangler**, **Circuit Breaker**, **Retry with backoff**.
- Multi-region actif/actif vs actif/passif.
- Micro-services vs monolithe modulaire.
- Event-driven architecture end-to-end.

## 1. Patterns essentiels

### Outbox Pattern (le must)
Probleme: comment publier un event + persister en DB **de facon atomique** ?

Solution: sauvegarder l'event dans la meme transaction, un worker publie ensuite.

```csharp
using var tx = await _db.Database.BeginTransactionAsync();
_db.Orders.Add(order);
_db.OutboxMessages.Add(new OutboxMessage
{
    Type = "OrderPlaced",
    Payload = JsonSerializer.Serialize(order),
    OccurredAt = DateTime.UtcNow
});
await _db.SaveChangesAsync();
await tx.CommitAsync();
```

Un worker lit la table Outbox et publie vers Service Bus (avec `MessageId` = OutboxId pour dedup).

### Saga (long-running transactions)
Orchestrator ou choreography. Ex: OrderSaga = Payment + Inventory + Shipping. Chaque etape a une **compensation**.

### Circuit Breaker + Retry (Polly)
```csharp
services.AddHttpClient<PaymentClient>()
    .AddStandardResilienceHandler(); // Polly built-in en .NET 8+
```

### Strangler
Migrer un legacy par tranches: nouveau code prend progressivement des routes. Front Door route par pattern.

### CQRS + Event Sourcing
Separe writes (commands) et reads (queries). Event Sourcing = state = replay des events. Utile pour audit et complexite metier, mais **cher**.

## 2. Multi-region

### Actif/Passif
Une region prod, l'autre en standby (SQL geo-replica read-only, App Service stopped ou capacite reduite). Failover manuel ou auto-failover group.

### Actif/Actif
Deux regions traitent des writes. Necessite:
- **Front Door** avec latency/priority routing.
- **Cosmos DB multi-master** ou **SQL sharding par region**.
- Design idempotent + conflict resolution.

```text
Users EU --------> Front Door ---> App EU (region 1)
Users US --------> Front Door ---> App US (region 2)
                                       |
                                       v
                                   Cosmos DB
                                   (multi-master global)
```

## 3. Micro-services vs monolithe modulaire

2026 verdict: **monolithe modulaire d'abord**. Split en micro-services **seulement quand l'organisation le necessite** (Conway's Law).

## 4. Cas d'usage reels
1. E-commerce: Outbox + Saga sur checkout.
2. Bank: CQRS + Event Sourcing pour ledger.
3. Global SaaS: Front Door + Cosmos multi-master + AKS multi-region.
4. Legacy migration: Strangler avec API Management devant.

## 5. Erreurs frequentes
| Piege | Consequence | Fix |
|---|---|---|
| Micro-services trop tot | Complexite operationnelle | Monolithe modulaire d'abord |
| Pas d'Outbox | Events perdus ou dupliques | Outbox + idempotence |
| Retry infini | Cascading failure | Circuit breaker + budget retries |
| Multi-region sans design idempotent | Conflits data | Cosmos multi-master OU sharding |
| Saga sans compensation | Etat incoherent | Definir toutes les compensations |

## 6. Bonnes pratiques
- Commencer simple, mesurer, evoluer.
- Idempotence des handlers **partout**.
- Circuit breaker + timeout + retry with jitter.
- Contract testing entre services.
- Documenter les SLO par service.
- Chaos engineering en pre-prod (chap. 32).

## 7. Exercices
1. Implemente Outbox + worker publisher dans une API .NET.
2. Ajoute Polly + circuit breaker sur un HttpClient.
3. Modelise une saga Checkout avec compensations.
4. Design un actif/actif avec Front Door + Cosmos multi-master.
5. Bonus: introduis chaos (delete pod, latency injection) et mesure la resilience.








