# GitHub Actions

## Ce que tu vas apprendre
- Structure d'un workflow: **jobs, steps, actions, reusable workflows**.
- **OIDC login vers Azure** (federated credential, aucun secret dans GH).
- Deploy une API .NET vers App Service + AKS.
- **Environments + approbations**, matrix builds, caching.
- Securite: `permissions:`, secrets scoping, dependabot.

## 1. Modele

```text
Repo
  .github/workflows/
    ci.yml       (build + test sur PR)
    cd.yml      (deploy sur main + tags)
  .github/CODEOWNERS
```

## 2. OIDC vers Azure (Workload Identity Federation)

Avant: `AZURE_CREDENTIALS` = JSON avec clientSecret. **Anti-pattern.**

2026:
1. App Registration Entra ID + Federated Credential:
   - Issuer: `https://token.actions.githubusercontent.com`
   - Subject: `repo:contoso/orders:ref:refs/heads/main`
   - Audience: `api://AzureADTokenExchange`
2. Assigne roles Azure a l'App Registration (`Contributor` sur RG cible).
3. Dans le workflow: `azure/login@v2` avec `client-id/tenant-id/subscription-id`. Zero secret.

## 3. Workflow CI/CD complet

`.github/workflows/cd.yml`:
```yaml
name: cd
on:
  push:
    branches: [main]

permissions:
  id-token: write   # requis pour OIDC
  contents: read

env:
  DOTNET_VERSION: '9.0.x'

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-dotnet@v4
        with: { dotnet-version: ${{ env.DOTNET_VERSION }} }
      - run: dotnet restore
      - run: dotnet build -c Release --no-restore
      - run: dotnet test -c Release --no-build --logger trx
      - run: dotnet publish src/OrdersApi -c Release -o publish --no-build
      - uses: actions/upload-artifact@v4
        with: { name: app, path: publish }

  deploy-staging:
    needs: build
    runs-on: ubuntu-latest
    environment: staging
    steps:
      - uses: actions/download-artifact@v4
        with: { name: app, path: publish }
      - uses: azure/login@v2
        with:
          client-id: ${{ vars.AZURE_CLIENT_ID }}
          tenant-id: ${{ vars.AZURE_TENANT_ID }}
          subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }}
      - uses: azure/webapps-deploy@v3
        with:
          app-name: api-orders-prod
          slot-name: staging
          package: publish

  swap-prod:
    needs: deploy-staging
    runs-on: ubuntu-latest
    environment: production    # approbation ici
    steps:
      - uses: azure/login@v2
        with:
          client-id: ${{ vars.AZURE_CLIENT_ID }}
          tenant-id: ${{ vars.AZURE_TENANT_ID }}
          subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }}
      - run: az webapp deployment slot swap -g rg-app -n api-orders-prod --slot staging --target-slot production
```

## 4. Deploy AKS via image ACR

```yaml
  build-image:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: azure/login@v2
        with: { client-id: ${{ vars.AZURE_CLIENT_ID }}, tenant-id: ${{ vars.AZURE_TENANT_ID }}, subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }} }
      - run: az acr build -r acrprod -t api-orders:${{ github.sha }} .

  deploy-aks:
    needs: build-image
    runs-on: ubuntu-latest
    steps:
      - uses: azure/login@v2
        with: { client-id: ${{ vars.AZURE_CLIENT_ID }}, tenant-id: ${{ vars.AZURE_TENANT_ID }}, subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }} }
      - uses: azure/aks-set-context@v4
        with: { cluster-name: aks-prod, resource-group: rg-aks }
      - run: |
          kubectl set image deployment/api-orders api=acrprod.azurecr.io/api-orders:${{ github.sha }}
          kubectl rollout status deployment/api-orders --timeout=5m
```

## 5. Reusable workflows

`.github/workflows/_dotnet-build.yml`:
```yaml
on: { workflow_call: { inputs: { project: { required: true, type: string } } } }
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-dotnet@v4
        with: { dotnet-version: '9.0.x' }
      - run: dotnet build ${{ inputs.project }} -c Release
```

Appel:
```yaml
  build:
    uses: ./.github/workflows/_dotnet-build.yml
    with: { project: src/OrdersApi }
```

## 6. Environments + approbations

Settings -> Environments -> `production` -> Required reviewers + Deployment branches (main only).

## 7. Cas d'usage reels
1. CI PR: build/test/lint sur PR + status check requis pour merge.
2. CD sur main -> staging + swap prod avec approbation.
3. Deploy image ACR + rollout AKS.
4. Terraform plan sur PR + apply sur main.

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `AADSTS700016` OIDC | Federated credential mal configure | Verifier subject exact `repo:org/repo:ref:refs/heads/main` |
| `permissions denied` push image | `id-token: write` manquant | Ajouter au workflow |
| Secret leak dans log | `echo $SECRET` | GH masque mais eviter, `::add-mask::` |
| Deploy race sur main | 2 workflows concurrents | `concurrency: { group: prod, cancel-in-progress: false }` |
| Cache invalide | Key trop generique | Include lockfile hash |

## 9. Bonnes pratiques
- **OIDC only**, jamais de secret `AZURE_CREDENTIALS`.
- `permissions:` explicite (min = `contents: read`).
- Environments avec approbations.
- Reusable workflows pour DRY.
- Cache nuget + docker layers.
- Dependabot + CodeQL actives.
- Pin actions par SHA (supply chain).

## 10. Exercices
1. Setup OIDC vers ta subscription (App Reg + Federated Credential).
2. Cree un workflow CI/CD build + test + deploy staging + swap prod.
3. Configure un environment `production` avec approbation.
4. Refactor en reusable workflow.
5. Bonus: pin toutes les actions par SHA et active CodeQL.








