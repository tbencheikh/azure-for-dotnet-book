# Landing Zones (CAF)

## Ce que tu vas apprendre
- Ce qu'est une **Landing Zone Azure** selon le Cloud Adoption Framework.
- Les composants d'une **ALZ (Azure Landing Zone) enterprise-scale**.
- Deployer une ALZ minimale et onboarder une app.

## 1. Pourquoi

Onboarder une app dans un tenant vide = 6 mois de setup securite/reseau/observabilite. Une **Landing Zone** = **socle standardise, deployable en quelques jours**, sur lequel toutes les apps atterrissent.

## 2. Architecture ALZ typique

```text
+------- Tenant -------+
| Root MG              |
|  +- Platform MG      |
|  |   +- connectivity (hub VNet, Firewall, Bastion, VPN/ER, DNS zones)
|  |   +- management   (Log Analytics, Sentinel, Automation, Backup)
|  |   +- identity     (Entra Connect / domain services)
|  +- Landing Zones MG
|  |   +- corp        (internal apps)
|  |   +- online      (internet-facing)
|  +- Sandbox MG       (dev experiments)
|  +- Decommissioned
+----------------------+
```

## 3. Ce que la LZ fournit gratuitement aux apps
- **Reseau**: hub-spoke, DNS prive resolue, connexion on-prem.
- **Securite baseline**: Policy Deny hors UE, TLS min, no public blobs, Defender for Cloud.
- **Identity**: MI patterns, groupes types, RBAC baselines.
- **Observabilite**: Log Analytics workspace central, retention 90j.
- **Cost**: budgets, tags obligatoires.
- **CI/CD**: pipelines templates.

Une app arrive avec **son subscription vide** + **un playbook onboarding**.

## 4. Comment on deploie ca

Options:
1. **ALZ Terraform accelerator** (Azure/terraform-azurerm-caf-enterprise-scale).
2. **ALZ Bicep** (Azure/ALZ-Bicep).
3. **Portal accelerator** (guide).

Exemple Terraform (extrait):
```hcl
module "alz" {
  source  = "Azure/caf-enterprise-scale/azurerm"
  version = "6.x"

  root_parent_id = data.azurerm_client_config.current.tenant_id
  root_id        = "contoso"
  root_name      = "Contoso"

  deploy_corp_landing_zones      = true
  deploy_online_landing_zones    = true
  deploy_management_resources    = true
  deploy_connectivity_resources  = true
  deploy_identity_resources      = true

  configure_management_resources = {
    settings = { log_analytics = { enabled = true } }
    location = "francecentral"
  }
}
```

## 5. Onboarder une app
1. Nouvelle subscription rattachee a `corp` ou `online`.
2. Peering spoke -> hub auto (Policy DINE).
3. Diagnostic Settings auto vers Log Analytics central.
4. Baseline tags + Policy heritees.
5. L'equipe app deploie **son** infra (App Service, SQL, KV...) via IaC.

## 6. Cas d'usage reels
1. Groupe multinational: 100+ subs, 20+ apps -> ALZ full.
2. PME: version light avec 1 MG + 2 subs + hub VNet.

## 7. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Trop d'onboarding manuel | LZ pas assez automatisee | Templates + IaC accelerator |
| Policies trop strictes | Deploy bloque | Test Audit + iteration |
| Cout hub | Firewall Premium + peerings | Verifier necessite + region |
| Silo IT central | Equipes app frustrees | Documenter contrats + self-service |

## 8. Bonnes pratiques
- Utiliser accelerators CAF officiels.
- Documenter le contrat LZ <-> app team.
- Versionner la LZ (v1.x, v2.x).
- Test bed sandbox pour changements ALZ.
- Reviews trimestrielles de la LZ.

## 9. Exercices
1. Deploie une ALZ minimale (Terraform) sur ton tenant.
2. Onboarde une subscription dans `corp`.
3. Deploie une app .NET dans cette sub.
4. Verifie: policies heritees, diagnostic settings auto, peering hub.








