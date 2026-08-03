# Azure Resource Manager (ARM)

## Ce que tu vas apprendre
- ARM = le **plan de controle** unique d'Azure.
- Hierarchie **Tenant > MG > Subscription > RG > Resource**.
- Providers et API versions.
- **Locks**, **tags**, **operations** et journal d'activite.
- Ce que Terraform / Bicep / CLI utilisent en dessous.

## 1. ARM est le seul point d'entree

```text
+----- Clients -----+       +---- ARM API ----+       +--- Resource Providers ---+
| Portal            |       | https://         |       | Microsoft.Web            |
| CLI               |       | management.      |       | Microsoft.Compute        |
| PowerShell        |------>|  azure.com       |------>| Microsoft.Storage        |
| Terraform / Bicep |       | REST + auth Entra |       | Microsoft.KeyVault       |
| SDK               |       +-------------------+       | ...                      |
+-------------------+                                   +--------------------------+
```

ARM:
- Verifie **auth Entra ID**.
- Verifie **RBAC**.
- Verifie **Policy**.
- Route au bon **Resource Provider**.
- Journalise dans l'**Activity Log**.

## 2. Hierarchie

```text
Tenant Entra ID
 |-- Management Group (Root)
     |-- MG 'Contoso'
         |-- MG 'Production'
             |-- Subscription 'sub-prod-01'
                 |-- Resource Group 'rg-app-prod'
                     |-- Resource 'app-orders-prod' (Microsoft.Web/sites)
```

RBAC + Policy heritent en cascade top-down.

## 3. Providers

Chaque service Azure = un provider ARM: `Microsoft.Web`, `Microsoft.Compute`, `Microsoft.Storage`, etc.

```bash
az provider list -o table
az provider show -n Microsoft.Web
az provider register --namespace Microsoft.KeyVault
```

Doit etre **registered** dans une subscription pour deployer les ressources de ce provider.

## 4. API versions

Chaque ressource a une API version:
```bicep
resource site 'Microsoft.Web/sites@2023-12-01' = { ... }
```

La version = contrat schema + features. **Pin explicitement**.

## 5. Tags et locks

### Tags
Metadata cle/valeur sur les ressources. Cout report, gouvernance.
```bash
az tag update --resource-id <id> --operation merge --tags env=prod owner=app-team
```

Convention type: `env`, `owner`, `costcenter`, `application`, `data-classification`.

### Locks
- **CanNotDelete** (recommande sur RG prod).
- **ReadOnly** (aucune modification, y compris config).

```bash
az lock create -n "prod-nodelete" --resource-group rg-app-prod --lock-type CanNotDelete
```

## 6. Deployments

Un deployment ARM = envoyer un template + params:
```bash
az deployment group create -g rg-app -f main.json -p @params.json
```

Modes:
- **Incremental** (defaut): ajoute/modifie sans supprimer ce qui n'est pas dans le template.
- **Complete**: aligne EXACTEMENT le RG sur le template (supprime le reste). **Dangereux**.

## 7. Activity Log

Historique de toutes les operations ARM: qui a fait quoi, quand.
```bash
az monitor activity-log list --resource-group rg-app-prod --start-time 2026-07-01
```

Envoyer vers Log Analytics via Diagnostic Settings (chap. 19).

## 8. Cas d'usage reels
1. Auto-shutdown de VMs dev via ARM tag + Azure Automation.
2. Blueprints / Landing Zones (chap. 29).
3. Investigation: qui a supprime cette DB ? -> Activity Log.
4. Cost breakdown par tag `costcenter`.

## 9. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `Provider not registered` | Provider pas enregistre | `az provider register --namespace ...` |
| Deployment `Complete` supprime tout | Mode Complete accidentel | Toujours `Incremental` (defaut) |
| Impossible de supprimer un RG | Lock CanNotDelete | Retirer le lock |
| Deploy tres lent | Ressources sequentielles | Depend uniquement du necessaire |
| Version API obsolete | Pas mise a jour | Pinning + veille |

## 10. Bonnes pratiques
- Toujours **Incremental**.
- Locks CanNotDelete sur RG prod.
- Tags obligatoires via Policy.
- Activity Log envoye a Log Analytics + retention.
- What-If avant deploy prod.

## 11. Exercices
1. Liste tous les providers enregistres dans ta subscription.
2. Ajoute un lock CanNotDelete sur un RG.
3. Exporte l'Activity Log des 24 dernieres heures.
4. Deploie un template en Incremental puis regarde l'operation dans l'Activity Log.








