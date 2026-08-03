# Management Groups (MG)

## Ce que tu vas apprendre
- Le role des MG dans la hierarchie Azure.
- Comment structurer des MG selon Cloud Adoption Framework (CAF).
- Assigner **Policy** + **RBAC** au niveau MG (herite en cascade).

## 1. Position

```text
Tenant Root Group (racine, non renommable)
 |-- MG 'Platform'
 |    |-- Sub 'connectivity'  (hub, VPN, DNS)
 |    |-- Sub 'management'    (Log Analytics, backup)
 |    |-- Sub 'identity'      (Entra Connect)
 |-- MG 'Landing Zones'
 |    |-- MG 'Corp' (internal)
 |    |    |-- Sub 'corp-prod'
 |    |    |-- Sub 'corp-nonprod'
 |    |-- MG 'Online' (internet-facing)
 |    |    |-- Sub 'app-prod'
 |    |    |-- Sub 'app-nonprod'
 |-- MG 'Sandbox' (dev libre, budget cape)
 |-- MG 'Decommissioned'
```

Ce modele CAF est le **standard entreprise**.

## 2. Ce qu'on assigne au niveau MG
- **Azure Policy**: interdire regions, imposer tags, refuser SKU non conformes.
- **RBAC**: roles herites vers les subs enfants.
- **Cost Management views**.

## 3. Cree une hierarchie via CLI

```bash
az account management-group create --name platform --display-name Platform
az account management-group create --name landing-zones --display-name "Landing Zones"
az account management-group create --name corp --parent landing-zones
az account management-group create --name online --parent landing-zones

# Rattacher une subscription
az account management-group subscription add --name corp --subscription <sub-id>
```

## 4. Terraform
```hcl
resource "azurerm_management_group" "platform" {
  display_name = "Platform"
  name         = "platform"
}

resource "azurerm_management_group" "landing_zones" {
  display_name = "Landing Zones"
  name         = "landing-zones"
}

resource "azurerm_management_group" "corp" {
  display_name               = "Corp"
  name                       = "corp"
  parent_management_group_id = azurerm_management_group.landing_zones.id
  subscription_ids           = [var.corp_prod_sub, var.corp_nonprod_sub]
}
```

## 5. Cas d'usage reels
1. Interdire les regions hors UE via Policy au niveau `Landing Zones`.
2. Imposer TLS 1.2 min sur tout Storage via Policy heritee.
3. Attribuer role `Reader` au FinOps sur toute la hierarchie.

## 6. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Policy trop restrictive brise les deploys | Assignment au tenant root | Scope MG specifique |
| RBAC trop large | Owner sur Landing Zones | Least privilege scope sub/RG |
| Delete impossible | MG avec subs enfants | Deplacer subs d'abord |

## 7. Bonnes pratiques
- Suivre le modele **CAF** par defaut.
- Nommer explicite (`Corp`, `Online`, `Sandbox`).
- IaC pour toute la hierarchie.
- Documenter chaque assignment Policy/RBAC.

## 8. Exercices
1. Cree la hierarchie CAF minimale via Terraform.
2. Assigne une Policy "Allowed locations = francecentral, francesouth" au niveau Landing Zones.
3. Deplace tes subs actuelles dans la bonne branche.








