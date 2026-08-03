# Introduction a Azure

## Ce que tu vas apprendre
- Qu'est-ce qu'Azure et **comment il se compare a AWS / GCP**.
- Les grandes familles de services.
- Les 3 modeles: **IaaS, PaaS, SaaS** (+ Serverless).
- Comment on paie: **consommation, reservations, savings plans**.

## 1. Ce qu'est Azure

Azure = plateforme cloud publique de Microsoft. Plus de **200 services** regroupes en categories: compute, storage, data, network, identity, IA, integration, DevOps, monitoring.

Lancee en 2010, elle est la #2 mondiale (derriere AWS).

## 2. Comparaison rapide

| Concept | Azure | AWS | GCP |
|---|---|---|---|
| Compute serveurless | Function App | Lambda | Cloud Functions |
| Serveur PaaS | App Service | Elastic Beanstalk / App Runner | App Engine |
| Kubernetes | AKS | EKS | GKE |
| Object storage | Blob | S3 | GCS |
| Relational DB | SQL Database | RDS | Cloud SQL |
| Auth | Entra ID | IAM Identity Center / Cognito | Cloud IAM |
| VNet | VNet | VPC | VPC |
| Managed Identity | Managed Identity | IAM Role (EC2/Lambda) | Service Account |

Regle: 90% des services ont un equivalent 1-a-1 entre les 3 clouds. Ce qui differencie: integration avec l'ecosysteme (Entra ID + M365 + GitHub cote Azure).

## 3. IaaS / PaaS / SaaS / Serverless

```text
+------ On-premise ------+  Tu geres tout: hard + OS + runtime + app + data
+--- IaaS (VM) ----------+  Tu geres: OS + runtime + app + data
+--- Containers (AKS) ---+  Tu geres: image + orchestration config + app + data
+--- PaaS (App Service) -+  Tu geres: app + data
+--- Serverless (Func) --+  Tu geres: code + trigger + data
+--- SaaS (M365) --------+  Tu utilises
```

Default en 2026: **PaaS / Serverless** sauf besoin explicite (OS, licence, latence).

## 4. Comment on paie

| Modele | Cas |
|---|---|
| **Consumption** (pay-as-you-go) | Par defaut, aucune commitment |
| **Reserved Instances** (1/3 ans) | VMs / SQL / Cosmos, -30 a -70% |
| **Savings Plans** (compute) | Engagement horaire, flexible entre families |
| **Spot** | VMs evictable, -80% |
| **Free tier** | Certains services (500Mo blob, 1M req Function/mois) |

## 5. Comment on interagit

- **Azure Portal** (UI web).
- **Azure CLI** (`az`, chap. 23).
- **PowerShell** (`Az.*`).
- **REST API** (ARM).
- **SDKs** (dotnet: `Azure.*` packages).
- **IaC**: Terraform, Bicep, Pulumi.

## 6. Cas d'usage classique .NET
1. **API + SPA**: App Service + Static Web App.
2. **Event-driven**: Function App + Service Bus + Storage.
3. **Micro-services**: AKS + ACR + Service Bus.
4. **Data pipeline**: Data Factory + Synapse.
5. **AI**: Foundry + Azure OpenAI.

## 7. Erreurs frequentes du debutant
| Piege | Consequence |
|---|---|
| Tout mettre en VM | Cher + tu geres l'OS |
| Coller la connection string dans le code | Fuite garantie |
| Un seul RG pour tout | Impossible a gerer |
| Owner sur la subscription au dev | Explosion couts / securite |

## 8. Bonnes pratiques
- **PaaS d'abord**, containers ensuite, VM en dernier ressort.
- Managed Identity partout.
- IaC des le debut.
- Tags obligatoires (env, owner, costcenter).
- Budget alerts.

## 9. Exercices
1. Cree ton compte Azure gratuit + credit 200$.
2. Cree un RG + un App Service Free tier + deploie une API hello world.
3. Explore le portail: subscriptions, RGs, ressources.
4. Regarde Cost Management, active un budget alerte 50%.





