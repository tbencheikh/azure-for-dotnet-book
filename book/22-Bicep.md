# Bicep

## Ce que tu vas apprendre
- Syntaxe Bicep + comparaison avec ARM JSON.
- **Modules** reutilisables, parameters, outputs.
- Deployment scopes: **RG, subscription, MG, tenant**.
- Commandes `az deployment` + What-If.
- Registry Bicep prive dans ACR.

## 1. Pourquoi Bicep
Bicep = DSL native Azure, compile en ARM JSON. Plus concis, IntelliSense complet, transparente. Alternative a Terraform si tu es 100% Azure.

Terraform vs Bicep:
| Critere | Terraform | Bicep |
|---|---|---|
| Multi-cloud | Oui | Non (Azure only) |
| State | Explicite (backend) | Implicite (ARM) |
| Preview | `terraform plan` | `az deployment ... --what-if` |
| Ecosysteme | Enorme | Croissant |

## 2. Syntaxe de base

`main.bicep`:
```bicep
targetScope = 'resourceGroup'

param location string = resourceGroup().location
param appName string
param sku string = 'P1v3'

var tags = { env: 'prod', owner: 'app-team' }

resource plan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: 'asp-${appName}'
  location: location
  sku: { name: sku }
  properties: { reserved: true } // Linux
  tags: tags
}

resource site 'Microsoft.Web/sites@2023-12-01' = {
  name: 'app-${appName}'
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'DOTNETCORE|9.0'
      alwaysOn: true
      minTlsVersion: '1.2'
    }
  }
  tags: tags
}

output siteId string = site.id
output principalId string = site.identity.principalId
```

## 3. Deployment scopes

```bicep
targetScope = 'subscription'

resource rg 'Microsoft.Resources/resourceGroups@2023-07-01' = {
  name: 'rg-app-prod'
  location: 'francecentral'
}

module appModule 'main.bicep' = {
  name: 'appDeploy'
  scope: rg
  params: { appName: 'orders' }
}
```

## 4. Modules reutilisables

`modules/keyvault.bicep`:
```bicep
param name string
param location string
param tenantId string = tenant().tenantId

resource kv 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: name
  location: location
  properties: {
    tenantId: tenantId
    sku: { family: 'A', name: 'standard' }
    enableRbacAuthorization: true
    enablePurgeProtection: true
  }
}

output kvUri string = kv.properties.vaultUri
```

Appel:
```bicep
module kv 'modules/keyvault.bicep' = {
  name: 'kvDeploy'
  params: { name: 'kv-app-prod', location: location }
}
```

## 5. Deploiement et paramètres externes

Bicep se deploye via Azure CLI, mais le plus propre est de separer la logique de deployment des valeurs d'environnement.

Exemple de fichier de paramètres `main.parameters.json`:
```json
{
  "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#",
  "contentVersion": "1.0.0.0",
  "parameters": {
    "appName": { "value": "orders" },
    "location": { "value": "francecentral" },
    "sku": { "value": "B1" }
  }
}
```

Commande de preview:
```bash
az deployment group what-if -g rg-app-prod -f main.bicep -p appName=orders
```

Commande de deployment:
```bash
az deployment group create -g rg-app-prod -f main.bicep -p appName=orders
```

Avec un fichier de paramètres:
```bash
az deployment group create -g rg-app-prod -f main.bicep -p @main.parameters.json
```

Et pour un scope subscription:
```bash
az deployment sub create -l francecentral -f infra.bicep
```

## 6. Conditions et boucles

Bicep supporte aussi des constructions simples pour adapter le template selon l'environnement.

```bicep
@allowed([ 'dev', 'prod' ])
param environment string = 'dev'

param allowedOrigins array = []

var isProd = environment == 'prod'
var corsOrigins = [for origin in allowedOrigins: 'https://${origin}']

resource site 'Microsoft.Web/sites@2023-12-01' = {
  name: 'app-demo'
  location: resourceGroup().location
  properties: {
    httpsOnly: true
    siteConfig: {
      alwaysOn: isProd
    }
  }
}

output corsOrigins array = corsOrigins
```

Ce pattern est utile pour:
- activer des features uniquement en prod;
- construire des listes dynamiques de valeurs;
- rendre un template plus flexible sans dupliquer le code.

## 7. Registry Bicep (modules partages)

```bash
az bicep publish-provider --provider-source foo/bar # rare
az bicep publish --file modules/keyvault.bicep --target br:acrprod.azurecr.io/bicep/modules/keyvault:1.0.0
```

Consommer:
```bicep
module kv 'br:acrprod.azurecr.io/bicep/modules/keyvault:1.0.0' = { ... }
```

## 8. Cas d'usage reels
1. Landing zone RG + Log Analytics + Key Vault.
2. App Service + SQL + KV + role assignments dans un fichier compact.
3. Module partage (KV, SQL, VNet) versionne dans ACR.
4. Deploiement multi-environnements via `main.parameters.dev.json` et `main.parameters.prod.json`.

## 9. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `The API version is invalid` | Mauvaise version ressource | `az provider list` ou VS Code IntelliSense |
| Deploy prend enorme | Regenere tout meme sans changement | `--mode Incremental` (defaut), verifier idempotence |
| Role assignment recree a chaque deploy | Nom guid non stable | `guid(scope, principalId, roleId)` |
| Circular reference | Modules qui se references | Extraire dependance commune |

## 10. Bonnes pratiques
- Modules par domaine (kv, sql, network).
- `guid()` pour les noms de role assignments.
- Params typees + valeurs par defaut.
- Registry Bicep dans ACR + versioning semver.
- What-If avant tout deploy prod.
- Fichiers `main.parameters.<env>.json` par env.
- Garder les templates lisibles et petits: un module = un domaine.

## 11. Exercices
1. Ecris un module Bicep App Service + Plan + MI.
2. Deploie-le sur 2 environnements (`dev`, `prod`) avec des params differents.
3. Publie le module dans ACR + consomme-le d'un autre repo.
4. Ajoute un role assignment idempotent avec `guid()`.
5. Bonus: subscription-scoped deployment qui cree RG + tout.








