# Azure DevOps

## Ce que tu vas apprendre
- Structure Azure DevOps: **Organization > Project > Repos/Pipelines/Boards/Artifacts**.
- Pipelines YAML: **stages, jobs, steps, templates**.
- **Service Connections** avec Workload Identity Federation (OIDC, sans secret).
- Deploy une API .NET vers App Service via slot swap.
- Environnements + approbations manuelles.

## 1. Structure

```text
Organization contoso
 +-- Project 'orders'
      +-- Repos     (git)
      +-- Pipelines (CI/CD)
      +-- Boards    (agile)
      +-- Artifacts (feeds nuget/npm)
      +-- Test Plans
```

## 2. Service Connection en OIDC (WLF)

Avant: creer un Service Principal + secret, le coller dans le Service Connection. Anti-pattern.

2026: **Workload Identity Federation**.
- Cree une App Registration + Federated Credential subject `sc://<org>/<project>/<sc-name>`.
- Le pipeline recoit un token OIDC ADO -> echange contre un token Entra ID.
- Aucun secret dans ADO.

## 3. Pipeline YAML: build + deploy

`azure-pipelines.yml`:
```yaml
trigger:
  branches: { include: [main] }

variables:
  buildConfiguration: Release

stages:
  - stage: Build
    jobs:
      - job: build
        pool: { vmImage: ubuntu-latest }
        steps:
          - task: UseDotNet@2
            inputs: { version: '9.0.x' }
          - script: dotnet restore && dotnet build -c $(buildConfiguration) --no-restore
          - script: dotnet test -c $(buildConfiguration) --no-build --logger trx --collect:"XPlat Code Coverage"
          - task: PublishTestResults@2
            inputs: { testResultsFormat: VSTest, testResultsFiles: '**/*.trx' }
          - script: dotnet publish src/OrdersApi -c $(buildConfiguration) -o $(Build.ArtifactStagingDirectory)/app --no-build
          - task: PublishPipelineArtifact@1
            inputs: { targetPath: $(Build.ArtifactStagingDirectory)/app, artifact: app }

  - stage: DeployStaging
    dependsOn: Build
    jobs:
      - deployment: staging
        environment: staging
        pool: { vmImage: ubuntu-latest }
        strategy:
          runOnce:
            deploy:
              steps:
                - task: AzureWebApp@1
                  inputs:
                    azureSubscription: sc-azure-prod   # WLF OIDC connection
                    appName: api-orders-prod
                    slotName: staging
                    package: $(Pipeline.Workspace)/app

  - stage: DeployProduction
    dependsOn: DeployStaging
    jobs:
      - deployment: prod
        environment: production   # approbation manuelle configuree ici
        pool: { vmImage: ubuntu-latest }
        strategy:
          runOnce:
            deploy:
              steps:
                - task: AzureAppServiceManage@0
                  inputs:
                    azureSubscription: sc-azure-prod
                    Action: 'Swap Slots'
                    WebAppName: api-orders-prod
                    SourceSlot: staging
                    TargetSlot: production
```

## 4. Environnements + approbations

Project Settings -> Environments -> `production` -> Checks -> **Approvals** (manager) + **Business hours** + **Branch control**.

## 5. Templates reutilisables

`templates/dotnet-build.yml`:
```yaml
parameters:
  - name: project
    type: string
steps:
  - task: UseDotNet@2
    inputs: { version: '9.0.x' }
  - script: dotnet build ${{ parameters.project }} -c Release
```

Appel:
```yaml
- template: templates/dotnet-build.yml
  parameters: { project: src/OrdersApi }
```

## 6. Cas d'usage reels
1. CI PR: build + test + lint + scan sur PR.
2. CD: main -> staging auto, prod avec approbation.
3. Multi-repo: pipeline template dans un repo `shared-pipelines`.
4. Deploiement IaC (Terraform/Bicep) puis app.

## 7. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `##[error] The pipeline is not valid` | YAML mal formate | Editor + linter ADO |
| SC expire | Secret rotate a la main | Passer en **Workload Identity Federation** |
| Deploy lent | Pas d'artifact cache | `PublishPipelineArtifact` + `DownloadPipelineArtifact` |
| Test flaky en CI | Environnement diff | Fixer versions + isolation |
| Approbation manquee | Env sans check | Configurer approvers |

## 8. Bonnes pratiques
- **Workload Identity Federation** (pas de secret).
- Templates YAML partages.
- Un env ADO par env Azure + checks.
- Trunk-based + branch protection.
- Cache dotnet nuget (`Cache@2`).
- Fail fast: lint + tests unit en premier stage.
- Traceability: chaque deploy tagge la release git.

## 9. Exercices
1. Cree un pipeline YAML CI qui build + test une API .NET.
2. Ajoute un service connection en WLF vers ta subscription.
3. Ajoute deux stages Staging + Prod avec swap.
4. Configure une approbation manuelle sur l'environnement Prod.
5. Bonus: extrais steps communs dans des templates YAML.








