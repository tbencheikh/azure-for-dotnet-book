# Azure Policy (Gouvernance)

## Ce que tu vas apprendre
- Ecrire une **Policy** custom + effets (Audit, Deny, DeployIfNotExists, Modify, Append).
- Assigner Policies + **initiatives** (bundle).
- **Remediation tasks** (fix auto pour les ressources non conformes).
- Compliance dashboard.

## 1. Modele

```text
+--- Policy Definition ---+   +--- Assignment ---+   +--- Evaluation ---+
| condition + effect      |-->| scope (MG/Sub/RG) |-->| Compliance %      |
+-------------------------+   +-------------------+   +-------------------+
                                                              |
                                                     Remediation (DINE, Modify)
```

## 2. Effets

| Effect | Comportement |
|---|---|
| **Audit** | Compte non conforme mais autorise |
| **Deny** | Refuse la creation |
| **Append** | Ajoute des proprietes (ex: tag) |
| **Modify** | Modifie une propriete existante |
| **DeployIfNotExists (DINE)** | Deploie une sub-ressource manquante (ex: Diagnostic settings) |
| **AuditIfNotExists** | Audit d'une sub-ressource |

## 3. Exemples utiles

### Deny: interdire regions hors UE
```json
{
  "if": {
    "not": {
      "field": "location",
      "in": ["francecentral", "francesouth", "westeurope", "northeurope"]
    }
  },
  "then": { "effect": "Deny" }
}
```

### Deny: TLS 1.2 minimum sur Storage
```json
{
  "if": {
    "allOf": [
      { "field": "type", "equals": "Microsoft.Storage/storageAccounts" },
      { "field": "Microsoft.Storage/storageAccounts/minimumTlsVersion", "notEquals": "TLS1_2" }
    ]
  },
  "then": { "effect": "Deny" }
}
```

### Modify: forcer un tag `env`
```json
{
  "if": {
    "allOf": [
      { "field": "tags['env']", "exists": "false" }
    ]
  },
  "then": {
    "effect": "Modify",
    "details": {
      "roleDefinitionIds": ["/providers/microsoft.authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c"],
      "operations": [ { "operation": "add", "field": "tags['env']", "value": "[parameters('envTag')]" } ]
    }
  }
}
```

### DINE: activer Diagnostic Settings vers Log Analytics automatiquement
Built-in policy "Configure Azure App Service to send diagnostic logs to Log Analytics workspace".

## 4. Initiatives

Bundle plusieurs policies. Ex: initiative "Baseline securite" = 30 policies (TLS, no admin, encryption at rest, Defender, tags...).

Built-in: **Azure Security Benchmark**, **NIST SP 800-53**, **PCI DSS**.

## 5. Remediation

Pour DINE/Modify, apres assignment:
```bash
az policy remediation create --name remediate-diag --policy-assignment <id>
```
Appplique le fix sur les ressources existantes non conformes.

## 6. Terraform
```hcl
resource "azurerm_policy_definition" "tls_min" {
  name         = "deny-storage-tls-lt-12"
  policy_type  = "Custom"
  mode         = "All"
  display_name = "Deny Storage < TLS 1.2"
  policy_rule  = file("${path.module}/policies/deny-storage-tls.json")
}

resource "azurerm_management_group_policy_assignment" "tls_min" {
  name                 = "deny-tls-lt-12"
  management_group_id  = azurerm_management_group.landing_zones.id
  policy_definition_id = azurerm_policy_definition.tls_min.id
}
```

## 7. Cas d'usage reels
1. Deny locations hors UE.
2. Deny SKU VM non economiques (>= D8s en dev).
3. Modify: force tag `costcenter` avec valeur par defaut.
4. DINE: Diagnostic Settings actives automatiquement sur toute nouvelle ressource.
5. Compliance report mensuel pour audit ISO/SOC2.

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Deploy bloque | Policy Deny trop stricte | Verifier compliance sur test env |
| DINE ne remedie pas les existantes | Pas de remediation task | `az policy remediation create` |
| Cout compliance | Trop de policies custom | Utiliser initiatives built-in |
| Modify sans role assignment | Role manquant sur SA de policy | Definir `roleDefinitionIds` |

## 9. Bonnes pratiques
- Initiatives built-in en priorite.
- Assignments au niveau MG (pas subscription).
- Test en Audit avant de passer Deny.
- Remediation tasks planifiees.
- Compliance dashboard suivi mensuellement.

## 10. Exercices
1. Assigne "Azure Security Benchmark" a une MG en Audit.
2. Ecris une Policy Deny custom (regions).
3. Ajoute une initiative custom qui bundle 3 policies.
4. Cree une remediation task.
5. Bonus: expose la compliance % dans un workbook.








