# Architecture Azure — vue globale

## Ce que tu vas apprendre
- Comment Azure est structure: **regions, availability zones, edge**.
- Categories de services: Compute, Storage, Data, Network, Identity, Integration, Monitoring, AI.
- Le Well-Architected Framework: **5 piliers** (Reliability, Security, Cost, Operational Excellence, Performance).
- Comment choisir entre PaaS / IaaS / SaaS / Containers / Serverless.

## 1. Structure physique

```text
         +---------------- Geography (EU, US, APAC) ----------------+
         |                                                          |
         |  +---------- Region: France Central ----------+          |
         |  |                                            |          |
         |  |  +--- AZ 1 ---+  +--- AZ 2 ---+  +--- AZ 3 ---+       |
         |  |  | Data hall  |  | Data hall  |  | Data hall  |       |
         |  |  +------------+  +------------+  +------------+       |
         |  +--------------------------------------------+          |
         |                                                          |
         |  Region jumelle: France South (paired)                   |
         +----------------------------------------------------------+

         Edge locations (Front Door, CDN): 200+ POPs mondiaux
```

- **Region** = grappe de datacenters (ex: France Central).
- **AZ** (Availability Zone) = datacenter physique separe dans la region. Latence < 2ms entre AZ.
- **Paired region** = region jumelle pour DR (ex: France Central <-> France South).

## 2. Categories de services

| Categorie | Exemples | Cas |
|---|---|---|
| **Compute** | App Service, Function, AKS, VM, Container Apps | Executer du code |
| **Storage** | Blob, Queue, Table, File, Disks | Persister |
| **Data** | SQL, Cosmos DB, PostgreSQL, Fabric | Structure |
| **Network** | VNet, Front Door, App GW, Firewall, VPN | Connecter |
| **Identity** | Entra ID, Managed Identity, B2C | Authentifier |
| **Integration** | Service Bus, Event Grid, Logic Apps, APIM | Communiquer |
| **Monitoring** | Azure Monitor, Log Analytics, App Insights, Sentinel | Observer |
| **AI** | Foundry, Azure OpenAI, AI Search | ML/IA |

## 3. IaaS vs PaaS vs SaaS vs Serverless

```text
+---- VM (IaaS) ----+  +--- App Service (PaaS) ---+  +--- Function (Serverless) ---+
| Tu geres OS+app   |  | Tu geres app seulement   |  | Tu geres code + trigger      |
| + scaling manuel  |  | + scaling declaratif     |  | + scale to zero, pay/exec    |
+-------------------+  +--------------------------+  +------------------------------+

+--- Containers (AKS, Container Apps) ---+
| Tu geres image + orchestration          |
+-----------------------------------------+
```

Regle: **PaaS / Serverless par defaut, IaaS uniquement si besoin OS-level**.

## 4. Well-Architected Framework

| Pilier | Question a se poser |
|---|---|
| **Reliability** | Quel est le SLO ? Comment survivre a une panne AZ / region ? |
| **Security** | Zero Trust ? MI ? RBAC scope minimal ? |
| **Cost** | Tag + budgets ? Reserved / Savings Plan ? Right-sizing ? |
| **Operational Excellence** | IaC ? CI/CD ? Observabilite ? Runbooks ? |
| **Performance** | Autoscale ? Caching ? P95 mesure ? |

Microsoft propose l'outil **Azure Advisor** + **WAF review** pour scorer.

## 5. Regions & compliance
- Choix region = **latence** + **compliance** (RGPD -> UE) + **cout** + **service availability**.
- Pair region pour DR.
- Sovereign clouds: Azure Government, Azure China (21Vianet).

## 6. Cas d'usage reels
1. App B2C EU: France Central + France South (DR) + Front Door global.
2. Machine learning: Sweden Central (dispo A100/H100).
3. Legacy lift & shift: VM + Azure Migrate.

## 7. Erreurs frequentes
| Erreur | Consequence |
|---|---|
| Pas de zones | Panne AZ -> app KO |
| Region eloignee de l'user | Latence |
| PaaS non zone redundant | Pas HA reel |
| Cross-region egress non prevu | Facture |

## 8. Bonnes pratiques
- Choix region documente + region jumelle identifiee.
- Zone redundant partout ou possible.
- Landing Zone (chap. 29) definie avant workloads.
- WAF review annuelle.

## 9. Exercices
1. Cartographie ta stack existante sur les 5 piliers WAF.
2. Identifie 3 services non zone-redundant. Corrige.
3. Calcule le RPO/RTO en cas de perte de la region primaire.








