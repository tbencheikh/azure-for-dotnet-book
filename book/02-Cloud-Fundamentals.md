# Fondamentaux du cloud

## Ce que tu vas apprendre
- Les 5 caracteristiques du cloud (NIST).
- **Elasticite vs scalabilite**.
- **Availability**, **durability**, **SLA**, **SLO**, **SLI**.
- **RPO / RTO** et le disaster recovery.
- Modele de **responsabilite partagee**.

## 1. Definition NIST

Le cloud a 5 caracteristiques:
1. **On-demand self-service** (portail / API).
2. **Broad network access** (internet).
3. **Resource pooling** (multi-tenancy).
4. **Rapid elasticity** (scale rapide).
5. **Measured service** (billing granulaire).

## 2. Elasticite vs Scalabilite

- **Scalabilite** = capacite a grandir en anticipant (up = plus gros, out = plus nombreux).
- **Elasticite** = capacite a grandir ET retrecir **automatiquement** selon la charge.

Azure exemples:
- Elastique: Function App Consumption, Container Apps, AKS Autoscaler.
- Scale manuel: VM Scale Sets sans autoscale, App Service Plan sans autoscale.

## 3. Availability, durability, SLA, SLO, SLI

| Terme | Definition | Exemple |
|---|---|---|
| **Availability** | % uptime | 99.95% (App Service Standard) |
| **Durability** | % de non-perte des donnees | 99.999999999 % (Blob GZRS) |
| **SLA** (Service Level Agreement) | Engagement du fournisseur | Azure = 99.95% ou credit |
| **SLO** (Objective) | Ton objectif interne | 99.9% pour l'API |
| **SLI** (Indicator) | La mesure concrete | `p95 latency`, `error rate` |

SLA composite (deux services en chaine):
> App Service (99.95%) x SQL (99.99%) = ~99.94%

## 4. RPO / RTO

- **RPO** (Recovery Point Objective) = combien de donnees on accepte de perdre. Ex: 1h.
- **RTO** (Recovery Time Objective) = combien de temps pour restaurer. Ex: 4h.

RPO faible -> replication synchrone (chere).
RTO faible -> stand-by chaud (cher).

## 5. Responsabilite partagee

```text
            IaaS      PaaS      SaaS
Data         Toi      Toi       Toi
App          Toi      Toi       MS
Runtime      Toi      MS        MS
OS           Toi      MS        MS
Hypervisor   MS       MS        MS
Hardware     MS       MS        MS
Network      MS       MS        MS
```

La securite, **c'est toujours en partie ta responsabilite** (identite, config, data).

## 6. Availability Zones

Une region Azure a >= 3 AZ. Deployer une app **zone redundant** = elle survit a la panne d'une AZ sans downtime.

A activer sur: App Service (P1v3+), SQL, Storage (ZRS), Service Bus (Premium), AKS.

## 7. Cost model concret

- Compute: prix par heure/exec.
- Storage: prix par GB stocke + operations.
- Network: **egress paye** (ingress gratuit).
- Data transfer cross-region: **paye**.

Regle: garder trafic intra-region autant que possible.

## 8. Erreurs frequentes
| Piege | Consequence |
|---|---|
| App Service B1 en prod | Pas de SLA |
| Storage LRS en prod | Pas de survie panne AZ |
| Backups jamais testes | Impossible de restaurer |
| Pas de measure des SLI | Impossible de savoir si SLO tenu |

## 9. Bonnes pratiques
- Ecrire SLO + SLI par service **avant** de designer.
- Zone redundancy partout ou possible.
- DR strategy (backup + region jumelle).
- Chaos test regulier.
- Cost tag par sous-produit.

## 10. Exercices
1. Ecris les SLO/SLI de ton service actuel.
2. Verifie: quels services critiques ne sont pas zone-redundant ?
3. Calcule RPO/RTO en cas de perte de region.
4. Estime l'egress mensuel de ton app.








