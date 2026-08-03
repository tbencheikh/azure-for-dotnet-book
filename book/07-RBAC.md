# RBAC (Tres detaille)

## Modele mental RBAC

Le flux RBAC a retenir est exactement:

Principal

-> Role Definition

-> Role Assignment

-> Scope

-> Permissions

Diagramme:

```text
+-----------+    +----------------+    +-------------------+
| Principal | -> | Role Definition| -> | Role Assignment    |
+-----------+    +----------------+    +-------------------+
                                        |
                                        v
                              +-------------------+
                              | Scope + Permission|
                              +-------------------+
```

## 1) Principal
Un principal est une identite Entra ID:
- utilisateur,
- groupe,
- service principal,
- managed identity.

Bonne pratique:
- attribuer les roles aux groupes plutot qu'aux utilisateurs individuels,
- utiliser managed identity pour les workloads Azure.

## 2) Role Definition
Un role definition definit ce qui est autorise.

Elements clefs:
- `Actions`: permissions management plane,
- `DataActions`: permissions data plane,
- `NotActions` / `NotDataActions`: exclusions.

## 3) Role Assignment
Le role assignment attache un principal a un role sur un scope.

Formule simple:
`Permissions effectives = Principal + Role Definition + Scope`

## 4) Scope
Scopes possibles:
- Management Group
- Subscription
- Resource Group
- Resource

Plus le scope est large, plus le risque est fort.

## 5) Permissions
Deux plans a distinguer:
- Management plane (ARM): creer/configurer des ressources.
- Data plane: acceder aux donnees d'un service (Blob, secrets Key Vault, etc.).

```text
+-----------+    +----------------+    +-------------------+
| Principal | -> | Role Definition| -> | Role Assignment    |
+-----------+    +----------------+    +-------------------+
                                        |
                                        v
                              +-------------------+
                              | Scope + Permission|
                              +-------------------+
```

## Roles importants (a connaitre)

### Roles generalistes
- Owner: controle total + delegation.
- Contributor: gestion des ressources sans delegation RBAC.
- Reader: lecture seule.
- User Access Administrator: gestion des role assignments.

### Roles reseau
- Network Contributor

### Roles compute et apps
- Virtual Machine Contributor
- Website Contributor (heritage; verifier selon cas)

### Roles data et securite
- Key Vault Administrator
- Key Vault Secrets User
- Storage Blob Data Owner
- Storage Blob Data Contributor
- Storage Blob Data Reader
- SQL DB Contributor (management)

### Roles Kubernetes
- Azure Kubernetes Service RBAC Admin
- Azure Kubernetes Service RBAC Writer
- Azure Kubernetes Service RBAC Reader

## Cas d'usage

### Cas 1: equipe produit
- Groupe `grp-app-dev-contrib` -> `Contributor` sur RG dev.
- Groupe `grp-app-prod-reader` -> `Reader` sur RG prod.

### Cas 2: pipeline CI/CD
- Service principal de pipeline -> `Contributor` sur RG cible.
- `User Access Administrator` uniquement si creation de role assignments necessaire.

### Cas 3: application en production
- Managed identity de Function App -> `Key Vault Secrets User` sur Key Vault.
- Managed identity -> `Storage Blob Data Contributor` sur compte Storage.

## Erreurs frequentes
- Donner `Owner` a tout le monde.
- Donner des roles individuels au lieu de groupes.
- Confondre management plane et data plane.
- Mettre des roles trop larges au scope subscription.
- Oublier la revue periodique des attributions.

## Bonnes pratiques
- Moindre privilege par defaut.
- Groupes Entra ID comme point d'entree RBAC.
- Scopes les plus petits possibles.
- Revue d'acces trimestrielle.
- PIM (Privileged Identity Management) pour roles privilegies.

## Azure CLI
```bash
# Lister les role definitions
az role definition list --name Contributor

# Affecter Reader a un groupe sur un RG
az role assignment create \
    --assignee-object-id <groupObjectId> \
    --assignee-principal-type Group \
    --role Reader \
    --scope /subscriptions/<subId>/resourceGroups/rg-app-prod-weu-01

# Verifier les attributions
az role assignment list \
    --scope /subscriptions/<subId>/resourceGroups/rg-app-prod-weu-01 \
    --output table
```

## PowerShell
```powershell
$scope = "/subscriptions/<subId>/resourceGroups/rg-app-prod-weu-01"
$groupObjectId = "<groupObjectId>"

New-AzRoleAssignment \
    -ObjectId $groupObjectId \
    -RoleDefinitionName "Reader" \
    -Scope $scope

Get-AzRoleAssignment -Scope $scope | Select-Object DisplayName, RoleDefinitionName, Scope
```

## Bicep (role assignment)
```bicep
targetScope = 'resourceGroup'

@description('Object ID of Entra group')
param principalId string

@description('Role definition ID for Reader')
param roleDefinitionId string = subscriptionResourceId(
    'Microsoft.Authorization/roleDefinitions',
    'acdd72a7-3385-48ef-bd42-f606fba81ae7'
)

resource roleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
    name: guid(resourceGroup().id, principalId, roleDefinitionId)
    properties: {
        roleDefinitionId: roleDefinitionId
        principalId: principalId
        principalType: 'Group'
    }
}
```

## Terraform (role assignment)
```hcl
resource "azurerm_role_assignment" "rg_reader" {
    scope                = "/subscriptions/<subId>/resourceGroups/rg-app-prod-weu-01"
    role_definition_name = "Reader"
    principal_id         = "<groupObjectId>"
}
```

## C# (.NET) - creation d'un role assignment
```csharp
using Azure.Identity;
using Azure.ResourceManager;
using Azure.ResourceManager.Authorization;
using Azure.ResourceManager.Authorization.Models;

var subscriptionId = Environment.GetEnvironmentVariable("AZURE_SUBSCRIPTION_ID");
var credential = new DefaultAzureCredential();
var armClient = new ArmClient(credential, subscriptionId);

var rgId = ResourceIdentifier.Parse(
        "/subscriptions/<subId>/resourceGroups/rg-app-prod-weu-01");

var roleAssignments = armClient.GetRoleAssignments(rgId);

var roleDefinitionId =
        "/subscriptions/<subId>/providers/Microsoft.Authorization/roleDefinitions/acdd72a7-3385-48ef-bd42-f606fba81ae7";

var data = new RoleAssignmentData
{
        PrincipalId = Guid.Parse("<groupObjectId>"),
        RoleDefinitionId = roleDefinitionId,
        PrincipalType = AuthorizationPrincipalType.Group
};

await roleAssignments.CreateOrUpdateAsync(
        Azure.WaitUntil.Completed,
        Guid.NewGuid().ToString(),
        data);
```

## Pipeline Azure DevOps (controle RBAC)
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
            az role assignment list \
                --scope /subscriptions/$(AZ_SUB_ID)/resourceGroups/rg-app-prod-weu-01 \
                --output table
```

## GitHub Actions (audit RBAC)
```yaml
name: rbac-audit

on:
    workflow_dispatch:

jobs:
    audit:
        runs-on: ubuntu-latest
        permissions:
            id-token: write
            contents: read
        steps:
            - uses: azure/login@v2
                with:
                    client-id: ${{ secrets.AZURE_CLIENT_ID }}
                    tenant-id: ${{ secrets.AZURE_TENANT_ID }}
                    subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
            - name: Export role assignments
                run: |
                    az role assignment list \
                        --all \
                        --query "[].{principal:principalName, role:roleDefinitionName, scope:scope}" \
                        -o table
```

## Architecture RBAC d'entreprise
```text
+-----------+    +----------------+    +-------------------+
| Principal | -> | Role Definition| -> | Role Assignment    |
+-----------+    +----------------+    +-------------------+
                                        |
                                        v
                              +-------------------+
                              | Scope + Permission|
                              +-------------------+
```

## Exercices
1. Modeliser les groupes RBAC pour une app avec 3 environnements.
2. Ecrire un role custom lecture + redemarrage App Service uniquement.
3. Donner a une managed identity l'acces data plane Blob sans `Owner`.
4. Mettre en place un audit mensuel des role assignments via pipeline.





