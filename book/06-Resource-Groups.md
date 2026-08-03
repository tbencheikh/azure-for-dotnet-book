# Resource Groups

## Qu'est-ce qu'un Resource Group ?
Un Resource Group (RG) est un conteneur logique Azure qui regroupe des ressources partageant un cycle de vie ou un contexte de gestion.

Un RG sert surtout a:
- gerer les droits (RBAC) a un scope intermediaire,
- appliquer des verrous et des policies,
- suivre les couts via tags et vues de facturation,
- organiser les operations (inventaire, suppression, automatisation).

## Pourquoi il existe ?
Sans RG, il faudrait gerer chaque ressource individuellement pour:
- les permissions,
- la gouvernance,
- les operations de maintenance,
- la suppression de fin de vie.

Le RG est donc le niveau pratique entre la subscription et la ressource.

## Peut-on mettre plusieurs applications dedans ?
Oui, techniquement.

Mais en pratique:
- acceptable pour petits projets ou prototypes,
- risque de confusion pour les grandes equipes,
- plus difficile pour l'isolation des droits, des couts et des deploiements.

Regle simple:
- petite equipe: plusieurs composants proches dans un meme RG,
- grande organisation: decouper par application et par environnement.

## Faut-il un RG par environnement ?
Souvent oui. C'est le meilleur compromis pour prod.

Pattern recommande:
- `rg-app-dev-weu-01`
- `rg-app-test-weu-01`
- `rg-app-prod-weu-01`

Avantages:
- isolation des incidents,
- droits plus stricts en prod,
- cycles de deploiement separes,
- tracking cout par environnement.

## Comment Microsoft travaille ?
Dans les environnements enterprise, la logique la plus frequente est:
- separation claire par environnement,
- conventions de nommage strictes,
- tags obligatoires,
- policy as code,
- RBAC au moindre privilege.

Schema courant:

```text
+--------------------+    +-------------------+    +-------------------+
| Subscription       | -> | RG par env        | -> | Ressources app    |
+--------------------+    +-------------------+    +-------------------+
                                                   |
                                                   v
                                         +-------------------+
                                         | Cout et gouvernance|
                                         +-------------------+
```

## Comment Amazon fait-il ?
Sur AWS, il n'existe pas l'equivalent exact du RG Azure.
L'organisation se fait plutot avec:
- comptes AWS (proche des subscriptions),
- tags,
- IAM,
- AWS Organizations + OUs.

Comparaison rapide:
- Azure RG: conteneur natif de ressources,
- AWS: regroupement principalement par compte, tags et conventions.

## Cas reels
### Cas 1: startup SaaS
- 1 subscription
- 3 RG: dev, staging, prod
- tagging simple (`env`, `owner`, `costCenter`)

### Cas 2: groupe international
- 1 management group par domaine metier
- 1 subscription par environnement sensible
- RG par application et region

### Cas 3: plateforme interne
- RG dedie reseau/hub
- RG dedie identite/secrets
- RG par equipe produit

## Erreurs classiques
- Tout mettre dans un seul RG pendant des annees.
- Utiliser le RG comme niveau de securite unique sans strategy subscription.
- Oublier les tags obligatoires.
- Donner `Owner` trop largement.
- Supprimer un RG sans evaluation d'impact.

## Bonnes pratiques
- Definir une convention de nommage stable.
- Definir des tags minimaux obligatoires.
- Separarer dev/test/prod.
- Appliquer des verrous (`CanNotDelete`) sur prod.
- Utiliser IaC (Bicep/Terraform) pour chaque RG.

## Architecture type
```text
+--------------------+    +-------------------+    +-------------------+
| Subscription       | -> | RG par env        | -> | Ressources app    |
+--------------------+    +-------------------+    +-------------------+
                                                   |
                                                   v
                                         +-------------------+
                                         | Cout et gouvernance|
                                         +-------------------+
```

## Azure CLI
```bash
az group create \
    --name rg-app-prod-weu-01 \
    --location westeurope \
    --tags env=prod app=app1 owner=platform

az group lock create \
    --name lock-prod-cannot-delete \
    --lock-type CanNotDelete \
    --resource-group rg-app-prod-weu-01
```

## PowerShell
```powershell
New-AzResourceGroup \
    -Name "rg-app-prod-weu-01" \
    -Location "westeurope" \
    -Tag @{ env = "prod"; app = "app1"; owner = "platform" }

New-AzResourceLock \
    -LockName "lock-prod-cannot-delete" \
    -LockLevel CanNotDelete \
    -ResourceGroupName "rg-app-prod-weu-01"
```

## Bicep
```bicep
targetScope = 'subscription'

@description('Resource group name')
param rgName string = 'rg-app-prod-weu-01'

@description('Resource group location')
param location string = 'westeurope'

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
    name: rgName
    location: location
    tags: {
        env: 'prod'
        app: 'app1'
        owner: 'platform'
    }
}
```

## Terraform
```hcl
terraform {
    required_version = ">= 1.7.0"
    required_providers {
        azurerm = {
            source  = "hashicorp/azurerm"
            version = "~> 4.0"
        }
    }
}

provider "azurerm" {
    features {}
}

resource "azurerm_resource_group" "app_prod" {
    name     = "rg-app-prod-weu-01"
    location = "westeurope"

    tags = {
        env   = "prod"
        app   = "app1"
        owner = "platform"
    }
}
```

## C# (.NET Azure Resource Manager SDK)
```csharp
using Azure.Identity;
using Azure.ResourceManager;
using Azure.ResourceManager.Resources;

var subscriptionId = Environment.GetEnvironmentVariable("AZURE_SUBSCRIPTION_ID");
var credential = new DefaultAzureCredential();
var armClient = new ArmClient(credential, subscriptionId);

var subscription = await armClient.GetDefaultSubscriptionAsync();
var data = new ResourceGroupData(AzureLocation.WestEurope)
{
        Tags =
        {
                ["env"] = "prod",
                ["app"] = "app1",
                ["owner"] = "platform"
        }
};

await subscription.GetResourceGroups().CreateOrUpdateAsync(
        Azure.WaitUntil.Completed,
        "rg-app-prod-weu-01",
        data);
```

## Pipeline Azure DevOps
```yaml
trigger:
- main

pool:
    vmImage: ubuntu-latest

steps:
- task: AzureCLI@2
    inputs:
        azureSubscription: 'sc-prod-platform'
        scriptType: 'bash'
        scriptLocation: 'inlineScript'
        inlineScript: |
            az group create \
                --name rg-app-prod-weu-01 \
                --location westeurope \
                --tags env=prod app=app1 owner=platform
```

## GitHub Actions
```yaml
name: create-rg

on:
    workflow_dispatch:

jobs:
    create-rg:
        runs-on: ubuntu-latest
        permissions:
            id-token: write
            contents: read
        steps:
            - uses: actions/checkout@v4
            - uses: azure/login@v2
                with:
                    client-id: ${{ secrets.AZURE_CLIENT_ID }}
                    tenant-id: ${{ secrets.AZURE_TENANT_ID }}
                    subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
            - name: Create RG
                run: |
                    az group create \
                        --name rg-app-prod-weu-01 \
                        --location westeurope \
                        --tags env=prod app=app1 owner=platform
```

## Exercices
1. Proposer une convention de nommage RG pour 3 environnements et 2 regions.
2. Ecrire la version Bicep et Terraform du meme RG.
3. Ajouter un lock et verifier son effet sur une suppression.
4. Construire un mini pipeline pour creer un RG de bac a sable.





