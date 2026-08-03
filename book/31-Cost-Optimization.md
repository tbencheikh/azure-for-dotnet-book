# Cost Optimization

## Ce que tu vas apprendre
- Comprendre la structure des couts Azure (compute, storage, egress, licences).
- Utiliser Cost Management, budgets et alertes.
- Optimiser via right-sizing, autoscale, reserved instances, savings plans, spot.
- Detecter le gaspillage (idle resources, over-provisioning).
- Mettre en place une culture FinOps dans une equipe .NET.

## 1. D'ou viennent les couts
Azure facture principalement:
- **Compute**: App Service Plan, VM, AKS nodes, Functions Premium.
- **Storage**: GB stockes + operations + retention.
- **Networking**: egress inter-region et sortant Internet, Private Endpoints, VPN Gateway.
- **Data services**: Azure SQL DTU/vCore, Cosmos DB RU/s, Log Analytics ingestion.
- **Licences**: Windows, SQL Server, support.

Regle simple: 80% du cout vient souvent de 20% des ressources. Identifie ces 20% avant tout.

## 2. Outils Azure natifs
- **Cost Management + Billing**: analyse par tag, RG, service, meter.
- **Azure Advisor**: recommendations right-sizing, reservations, idle detection.
- **Budgets**: seuils avec action group (email, webhook, Logic App).
- **Pricing Calculator**: estimation avant deploiement.
- **TCO Calculator**: comparaison on-prem vs Azure.

```bash
# Voir les couts du mois par service
az consumption usage list --start-date 2026-07-01 --end-date 2026-07-31 \
  --query "[].{svc:instanceName, cost:pretaxCost}" -o table

# Creer un budget mensuel avec alerte a 80%
az consumption budget create --budget-name budget-prod \
  --amount 5000 --time-grain Monthly \
  --start-date 2026-07-01 --end-date 2027-07-01 \
  --category Cost --resource-group rg-app-prod
```

## 3. Leviers d'optimisation

### 3.1 Right-sizing
Beaucoup de plans App Service ou VM sont sur-dimensionnes. Utilise Advisor + Monitor pour verifier CPU/RAM moyens sur 30 jours. Si < 30% en moyenne, descend d'un tier.

### 3.2 Autoscale
- App Service et VMSS: scale rules sur CPU, queue length, HTTP requests.
- AKS: cluster autoscaler + HPA.
- Functions Consumption / Container Apps: scale-to-zero natif.

### 3.3 Reserved instances et Savings Plans
- **Reserved Instances**: 1 ou 3 ans, jusqu'a -72%. Cible workloads stables (SQL, VM production).
- **Savings Plans for Compute**: -65% en moyenne, flexibilite entre services compute.
- **Azure Hybrid Benefit**: reutilise licences Windows Server / SQL Server on-prem.

### 3.4 Spot instances
VMSS Spot ou AKS node pool Spot: -60 a -90%. A utiliser pour batch, CI/CD runners, workloads tolerants a l'eviction.

### 3.5 Storage tiers
- Blob Hot / Cool / Cold / Archive selon frequence d'acces.
- Lifecycle policies pour migrer automatiquement.
- Supprimer les vieux snapshots managed disks.

### 3.6 Log Analytics
Souvent poste 2 ou 3 en cout. Actions:
- Retention adaptee (30 jours par default, plus si compliance).
- Table-level retention et Basic Logs.
- Filtrer a la source (DCR / diagnostic settings) au lieu d'ingerer tout.

## 4. Gaspillages classiques
| Gaspillage | Detection | Fix |
|---|---|---|
| VM idle | Advisor + CPU < 5% sur 30j | Deallocate ou downsize |
| Disks orphelins | Query Resource Graph | Delete apres verification |
| Public IP non attachee | Resource Graph | Delete |
| App Service Plan vide | Portal ou script | Delete |
| Dev / test 24/7 | Cost Management | Auto-shutdown ou start/stop schedule |
| Log Analytics verbose | Analyse par table | Baisser verbosite / retention |

Requete Resource Graph pour disks orphelins:
```kusto
Resources
| where type == "microsoft.compute/disks"
| where properties.diskState == "Unattached"
| project name, resourceGroup, location, sizeGb=properties.diskSizeGB
```

## 5. Tagging et allocation
Sans tags, impossible d'allouer les couts. Standards recommandes:
- `env` (dev / test / prod)
- `owner` (team / mail)
- `costcenter`
- `app`
- `criticality`

Applique via Azure Policy (deny ou modify) pour garantir la coherence. Voir chapitre Governance.

## 6. Cas d'usage reels
1. Startup: budgets + auto-shutdown dev + tier B/S pour prod.
2. PME: Reservations 1 an sur socle stable + Spot pour batchs.
3. Grand groupe: Enterprise Agreement + Savings Plans + FinOps team + showback par cost center.

## 7. Erreurs frequentes
- Optimiser sans mesurer: attendre 2 a 4 semaines de donnees.
- Acheter des reservations sur workloads instables.
- Supprimer un disk / snapshot sans backup.
- Oublier l'egress inter-region dans les archis multi-region.
- Compter uniquement le cout Azure et oublier le cout d'exploitation.

## 8. Bonnes pratiques
- Budgets + alertes des jour 1.
- Tags obligatoires via Policy.
- Revue mensuelle FinOps (equipe + finance + tech lead).
- Automatiser start/stop des envs non-prod.
- Reservations et Savings Plans sur la baseline stable uniquement.
- Suivre un KPI clair: cout / utilisateur, cout / transaction, cout / feature.

## 9. Exercices
1. Configure un budget mensuel avec alerte 50 / 80 / 100%.
2. Ecris une requete Resource Graph qui detecte les disks orphelins.
3. Passe un blob container en lifecycle Hot -> Cool apres 30 jours.
4. Ajoute autoscale sur App Service Plan avec regle CPU > 70%.
5. Bonus: script PowerShell qui deallocate les VM dev de 20h a 7h.
