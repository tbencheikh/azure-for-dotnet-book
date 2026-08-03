# Azure CLI

## Ce que tu vas apprendre
- Installer `az`, se connecter, choisir subscription/tenant.
- Les commandes qui reviennent tous les jours.
- `--query` (JMESPath) et `-o table/json/tsv`.
- Scripts idempotents en bash / PowerShell.
- Alternatives: **`azd`** (Azure Developer CLI), **Cloud Shell**.

## 1. Installer et se connecter

```bash
# Windows: winget install Microsoft.AzureCLI
# macOS:   brew install azure-cli
# Linux:   curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash

az login
az account list -o table
az account set --subscription "Prod Subscription"
```

En CI:
```bash
az login --service-principal -u $CLIENT_ID -p $CLIENT_SECRET --tenant $TENANT_ID
# ou OIDC federated:
az login --service-principal -u $CLIENT_ID --tenant $TENANT_ID --federated-token $ID_TOKEN
```

## 2. Commandes du quotidien

### Resource groups
```bash
az group create -n rg-app-prod -l francecentral
az group list -o table
az group delete -n rg-old --yes --no-wait
```

### App Service
```bash
az webapp up -g rg-app -n api-orders --runtime "DOTNET:9.0" --sku P1v3
az webapp deployment slot create -g rg-app -n api-orders --slot staging
az webapp deployment slot swap -g rg-app -n api-orders --slot staging --target-slot production
az webapp log tail -g rg-app -n api-orders
```

### Storage / Key Vault
```bash
az storage account create -n stprodapp001 -g rg-data -l francecentral --sku Standard_ZRS
az keyvault create -n kv-app-prod -g rg-data --enable-rbac-authorization true
az keyvault secret set --vault-name kv-app-prod -n SqlPwd --value "$(openssl rand -base64 32)"
```

### RBAC
```bash
PRINCIPAL=$(az webapp identity show -g rg-app -n api-orders --query principalId -o tsv)
az role assignment create --assignee-object-id $PRINCIPAL \
  --assignee-principal-type ServicePrincipal \
  --role "Key Vault Secrets User" \
  --scope $(az keyvault show -n kv-app-prod --query id -o tsv)
```

### AKS
```bash
az aks create -g rg-aks -n aks-prod --enable-managed-identity \
  --enable-oidc-issuer --enable-workload-identity \
  --network-plugin azure --network-plugin-mode overlay --network-dataplane cilium
az aks get-credentials -g rg-aks -n aks-prod
az aks update -g rg-aks -n aks-prod --attach-acr acrprod
```

## 3. Query JMESPath

```bash
# Nom + region de toutes les web apps
az webapp list --query "[].{name:name, region:location}" -o table

# Filtrer
az vm list --query "[?location=='francecentral'].name" -o tsv

# Extraire un id
az keyvault show -n kv-app-prod --query id -o tsv
```

## 4. Script idempotent bash

```bash
#!/usr/bin/env bash
set -euo pipefail

RG="rg-app-prod"
LOC="francecentral"
APP="api-orders-prod"

az group show -n $RG >/dev/null 2>&1 || az group create -n $RG -l $LOC

az webapp show -g $RG -n $APP >/dev/null 2>&1 || \
  az webapp up -g $RG -n $APP --runtime "DOTNET:9.0" --sku P1v3
```

## 5. azd (Azure Developer CLI)

`azd` = superset qui packagete `code + infra + deploy` dans un template.
```bash
azd init --template todo-csharp-cosmos-sql
azd up   # provision + deploy
azd down # cleanup
```

## 6. Cloud Shell

Bash / PowerShell dans le portail Azure. Persistant via Storage. Utile pour scripts one-shot ou debug prod.

## 7. Cas d'usage reels
1. Bootstrap d'un env dev avec un script.
2. Diagnostic prod: `az webapp log tail`, `az monitor activity-log list`.
3. Rotation de secrets scriptee.
4. Nettoyage RG de test.

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `az: command not found` en CI | Pas installe dans l'image | Image `azurecli` officielle ou `apt install` |
| Multi-tenant confusion | Mauvaise subscription active | `az account set` explicite en debut de script |
| Extension manquante | Feature preview | `az extension add --name <ext>` |
| Rate limit ARM | Trop d'appels paralleles | Batcher, throttler, `--no-wait` |

## 9. Bonnes pratiques
- Scripts idempotents (verifier avant creer).
- `set -euo pipefail` en bash.
- Login OIDC en CI, jamais de secret.
- Version pinned `az` en CI (`azure-cli:2.65.0`).
- Utiliser `--only-show-errors` en scripts.

## 10. Exercices
1. Ecris un script bash qui cree RG + KV + Storage + App Service en idempotent.
2. Refais en PowerShell avec `Az.*` modules.
3. Utilise `--query` pour extraire les principaux id.
4. Passe le script en pipeline GH Actions avec OIDC login.
5. Bonus: transforme en `azd` template.








