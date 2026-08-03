# Azure Container Registry (ACR)

## Ce que tu vas apprendre
- SKUs **Basic / Standard / Premium** (geo-replication, Private Endpoint).
- Auth: **admin user (a bannir)** vs **Entra ID (AcrPull/AcrPush)**.
- Build dans le cloud (`az acr build`) + tasks + webhooks.
- Integrer ACR avec **AKS**, **App Service**, **Function App**.
- Image scanning avec **Defender for Containers**.

## 1. Vue d'ensemble

```text
+---- dev / CI ----+     az acr build       +----- ACR (registry) -----+
| Dockerfile       |----------------------> |  acrprod.azurecr.io      |
+------------------+                         |  repos, tags, signed     |
                                             +--------------------------+
                                                     |
                                                     | AcrPull (RBAC)
                                                     v
                                             +--------------------------+
                                             |  AKS / App Service /     |
                                             |  Function App / ACI      |
                                             +--------------------------+
```

## 2. SKUs

| SKU | Storage | Geo-replication | Private Endpoint | Cas |
|---|---|---|---|---|
| **Basic** | 10 GB | Non | Non | Dev |
| **Standard** | 100 GB | Non | Non | Prod small |
| **Premium** | 500 GB | **Oui** | **Oui** | Prod entreprise |

Regle: **Premium** en prod pour Private Endpoint + geo-replication multi-region.

## 3. Auth

| Methode | Verdict |
|---|---|
| **Admin user** (login/password) | A desactiver. Un compte partage = anti-pattern. |
| **Service Principal** (client id + secret) | Legacy. |
| **Managed Identity + role AcrPull/AcrPush** | Standard 2026. |

Roles:
- **AcrPull** = pull image (runtime AKS, App Service...).
- **AcrPush** = push image (CI/CD).
- **AcrDelete** = suppression.

## 4. Build dans le cloud (pas de Docker local)

```bash
az acr build \
  --registry acrprod \
  --image api-orders:v1.0.0 \
  --file Dockerfile \
  .
```

Avantages: pas de Docker local, build sur infra Azure, cache multi-arch, signature.

## 5. Integrer avec AKS
```bash
# Rattache ACR a AKS (le kubelet MI recoit AcrPull)
az aks update -g rg-aks -n aks-prod --attach-acr acrprod
```

## 6. Integrer avec App Service / Function App
```bash
az webapp create \
  -g rg-app -p asp-app-prod -n api-orders-prod \
  --deployment-container-image-name acrprod.azurecr.io/api-orders:v1.0.0

# Managed Identity + role AcrPull
az role assignment create \
  --assignee <mi-object-id> \
  --role "AcrPull" \
  --scope $(az acr show -n acrprod --query id -o tsv)
```

## 7. Tasks + webhooks

**ACR Tasks**: build automatique sur push git ou base image update.
```bash
az acr task create \
  --registry acrprod \
  --name build-orders \
  --context https://github.com/contoso/orders.git#main \
  --file Dockerfile \
  --image api-orders:{{.Run.ID}}
```

**Webhooks**: notifie AKS/App Service qu'une nouvelle image est disponible.

## 8. Terraform
```hcl
resource "azurerm_container_registry" "acr" {
  name                = "acrprod"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "Premium"
  admin_enabled       = false
  public_network_access_enabled = false
  georeplications {
    location = "northeurope"
  }
}

resource "azurerm_role_assignment" "aks_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id
}
```

## 9. Securite
- **Admin user disabled**.
- **Public network disabled** + Private Endpoint en Premium.
- **Content trust / signature** (Notation, sigstore).
- **Defender for Containers**: scan CVE au push + runtime.
- **Retention policies**: supprime les tags > 30j untagged.
- **Repo scope RBAC**: role au niveau du repository, pas du registry.

## 10. Cas d'usage reels
1. **CI GitHub Actions** builde + pushe (OIDC + AcrPush).
2. **AKS** pull en AcrPull via kubelet MI.
3. **Multi-region**: geo-replication + Private Endpoints multiples.
4. **Base image drift**: ACR Task rebuild auto quand `dotnet/aspnet:9.0` change.

## 11. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `unauthorized: authentication required` | Pas de role AcrPull sur MI | `az role assignment create ... AcrPull` |
| `manifest unknown` | Mauvais tag | Verifier tag ou activer immutability |
| Push slow depuis dev | Public + region eloignee | Utiliser `az acr build` (dans le cloud) |
| Image trop lourde | Multistage manquant, base image trop grosse | Multi-stage + `dotnet/aspnet` (pas SDK) |
| Vuln non detectees | Defender pas active | Activer Defender for Containers |

## 12. Bonnes pratiques
- **Premium** en prod.
- Admin **desactive**.
- MI + AcrPull/AcrPush.
- Immutable tags (v1.0.0, jamais `latest` en prod).
- Retention policy.
- Scan CVE au push.
- Signature Notation/sigstore pour supply chain.

## 13. Exercices
1. Cree un ACR Premium + Private Endpoint.
2. Build ton API .NET avec `az acr build`.
3. Attache l'ACR a AKS et deploie l'image.
4. Ecris une ACR Task qui rebuild sur push git.
5. Bonus: active Defender for Containers et analyse un rapport.








