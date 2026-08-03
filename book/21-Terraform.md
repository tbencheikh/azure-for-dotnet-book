# Terraform

## Terraform en 60 secondes
Terraform permet de decrire l'infrastructure dans des fichiers texte (`.tf`) puis d'appliquer ces changements de maniere reproductible.

Idee cle:
- vous decrivez l'etat cible,
- Terraform calcule la difference,
- Terraform applique ce qu'il faut.

## Pourquoi Terraform sur Azure ?
- Meme approche pour plusieurs clouds.
- Bon decoupage en modules reutilisables.
- Tres bon pour industrialiser des plateformes et des environnements.

## Concepts fondamentaux simples
- `provider`: plugin qui parle a Azure (`azurerm`).
- `resource`: objet a creer (RG, Storage, App Service, etc.).
- `variable`: parametre d'entree.
- `output`: valeur de sortie.
- `state`: memoire de ce qui existe deja.
- `plan`: previsualisation des changements.

## Cycle de travail
```text
+----------------+    +-------------------+    +-------------------+
| Write .tf      | -> | terraform plan    | -> | terraform apply   |
+----------------+    +-------------------+    +-------------------+
                                              |
                                              v
                                     +-------------------+
                                     | State fiable      |
                                     +-------------------+
```

## Structure recommandee d'un projet
```text
infra/
    modules/
        resource-group/
        app-service/
        storage/
    env/
        dev/
            main.tf
            variables.tf
            terraform.tfvars
        prod/
            main.tf
            variables.tf
            terraform.tfvars
```

## Exemple minimal: Resource Group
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

resource "azurerm_resource_group" "main" {
    name     = "rg-demo-dev-weu-01"
    location = "westeurope"

    tags = {
        env   = "dev"
        owner = "platform"
    }
}
```

## Variables et environnements
`variables.tf`:
```hcl
variable "environment" {
    type        = string
    description = "Environment name (dev, test, prod)"
}

variable "location" {
    type        = string
    description = "Azure region"
    default     = "westeurope"
}
```

`terraform.tfvars` (dev):
```hcl
environment = "dev"
location    = "westeurope"
```

## Backend d'etat distant (important)
Le state local est risquee en equipe. Utilisez un backend distant Azure Blob.

```hcl
terraform {
    backend "azurerm" {
        resource_group_name  = "rg-tfstate-prod-weu-01"
        storage_account_name = "sttfstateprodweu01"
        container_name       = "tfstate"
        key                  = "platform/dev.terraform.tfstate"
        use_azuread_auth     = true
    }
}
```

## Authentification recommandee
Priorites:
1. OIDC (GitHub Actions / Azure DevOps)
2. Managed Identity (si execution dans Azure)
3. Service Principal (dernier recours, sans secret en clair)

## Azure CLI pour Terraform
```bash
# Initialiser
terraform init

# Verifier le style et la syntaxe
terraform fmt -recursive
terraform validate

# Previsualiser
terraform plan -out tfplan

# Appliquer
terraform apply tfplan

# Detruire (en environnement de test)
terraform destroy
```

## Architecture cible type
```text
+----------------+    +-------------------+    +-------------------+
| Write .tf      | -> | terraform plan    | -> | terraform apply   |
+----------------+    +-------------------+    +-------------------+
                                              |
                                              v
                                     +-------------------+
                                     | State fiable      |
                                     +-------------------+
```

## Cas d'usage
- Provisionner un environnement dev en 5 minutes.
- Cloner le meme socle en test/prod avec peu de differences.
- Standardiser des stacks applicatives pour plusieurs equipes.

## Erreurs frequentes
- State local partage par email ou Teams.
- Pas de `terraform plan` en pipeline avant `apply`.
- Variables sensibles dans les fichiers commites.
- Ressources creees a la main hors Terraform (drift non gere).
- Version provider non verrouillee.

## Bonnes pratiques
- Verrouiller les versions Terraform et providers.
- Mettre le state dans Azure Storage avec auth Entra.
- Organiser en modules simples et lisibles.
- Avoir une strategie de nommage globale.
- Executer `fmt`, `validate`, `plan` dans la CI.
- Faire relire les plans en pull request.

## Pipeline Azure DevOps
```yaml
trigger:
- main

pool:
    vmImage: ubuntu-latest

steps:
- task: AzureCLI@2
    inputs:
        azureSubscription: 'sc-platform-dev'
        scriptType: 'bash'
        scriptLocation: 'inlineScript'
        inlineScript: |
            terraform init
            terraform fmt -check
            terraform validate
            terraform plan -out tfplan
```

## GitHub Actions
```yaml
name: terraform-plan

on:
    pull_request:
        paths:
            - 'infra/**'

jobs:
    plan:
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
            - uses: hashicorp/setup-terraform@v3
            - name: Terraform Plan
                working-directory: infra/env/dev
                run: |
                    terraform init
                    terraform fmt -check
                    terraform validate
                    terraform plan
```

## C# et Terraform: comment les combiner
Pattern simple:
- Terraform cree l'infrastructure.
- C# deploie l'application et utilise la configuration injectee.
- Les secrets restent dans Key Vault, jamais dans le code.

## Exercices
1. Ecrire un module `resource-group` reutilisable avec tags obligatoires.
2. Creer deux environnements (`dev`, `prod`) avec backend distant.
3. Ajouter un pipeline qui fait `fmt`, `validate`, `plan`.
4. Simuler un drift, puis corriger via Terraform.




