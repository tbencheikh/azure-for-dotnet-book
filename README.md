# Azure for .NET Book

Livre pratique en Markdown pour comprendre Azure en profondeur avec une approche terrain.

Objectifs:
- Expliquer Azure de maniere pedagogique, du fondamental a l'architecture avancee.
- Couvrir la gouvernance, la securite, le reseau, la plateforme et le delivery.
- Fournir des exemples concrets: Azure CLI, Bicep, Terraform, PowerShell, C#, React, Azure DevOps et GitHub Actions.

Ce repository contient:
- `book/`: chapitres du livre
- `diagrams/`: sources Mermaid reutilisables
- `labs/`: exercices pratiques et enonces
- `images/`: images exportees
- `samples/`: exemples de code complets

## Lecture recommandee

1. Fondations: chapitres 00 a 06
2. Identite et securite: chapitres 07 a 12
3. Data et messaging: chapitres 13 a 15
4. Conteneurs et reseau: chapitres 16 a 18
5. Observabilite et protection: chapitres 19 a 20
6. IaC et outillage: chapitres 21 a 23
7. CI/CD et delivery: chapitres 24 a 25
8. Architectures de reference: chapitres 26 a 30

## Sommaire des chapitres

- [00 - Preface](book/00-Preface.md)
- [01 - Azure Introduction](book/01-Azure-Introduction.md)
- [02 - Cloud Fundamentals](book/02-Cloud-Fundamentals.md)
- [03 - Azure Architecture](book/03-Azure-Architecture.md)
- [04 - Resource Manager](book/04-Resource-Manager.md)
- [05 - Subscriptions](book/05-Subscriptions.md)
- [06 - Resource Groups](book/06-Resource-Groups.md)
- [07 - RBAC](book/07-RBAC.md)
- [08 - Managed Identity](book/08-Managed-Identity.md)
- [09 - App Service](book/09-App-Service.md)
- [10 - Function App](book/10-Function-App.md)
- [11 - Storage](book/11-Storage.md)
- [12 - Key Vault](book/12-KeyVault.md)
- [13 - Azure SQL](book/13-AzureSQL.md)
- [14 - Service Bus](book/14-Service-Bus.md)
- [15 - Event Grid](book/15-Event-Grid.md)
- [16 - Azure Container Registry](book/16-Azure-Container-Registry.md)
- [17 - AKS](book/17-AKS.md)
- [18 - Azure Networking](book/18-Azure-Networking.md)
- [19 - Monitoring](book/19-Monitoring.md)
- [20 - Security](book/20-Security.md)
- [21 - Terraform](book/21-Terraform.md)
- [22 - Bicep](book/22-Bicep.md)
- [23 - Azure CLI](book/23-Azure-CLI.md)
- [24 - Azure DevOps](book/24-Azure-DevOps.md)
- [25 - GitHub Actions](book/25-GitHub-Actions.md)
- [26 - React + API + Functions + SQL + Storage](book/26-React-API-Functions-SQL-Storage-Architecture.md)
- [27 - Management Groups](book/27-Management-Groups.md)
- [28 - Governance Policies](book/28-Governance-Policies.md)
- [29 - Landing Zones](book/29-Landing-Zones.md)
- [30 - Advanced Architectures](book/30-Advanced-Architectures.md)

### Bonus

- [31 - Cost Optimization](book/31-Cost-Optimization.md)
- [32 - Disaster Recovery](book/32-Disaster-Recovery.md)
- [33 - Entra ID and Identity Governance](book/33-Entra-ID-and-Identity-Governance.md)
- [34 - FinOps and Governance Operating Model](book/34-FinOps-and-Governance-Operating-Model.md)
- [35 - Production Readiness Checklist](book/35-Production-Readiness-Checklist.md)

## Positionnement du contenu

- Niveau: debutant a avance
- Format: theorie + pratique + erreurs frequentes + bonnes pratiques + exercices
- Audience: dev .NET, architectes cloud, tech leads, SRE/DevOps

## Note de construction

Le livre est organise comme un vrai projet editable. Les chapitres 06 (Resource Groups) et 07 (RBAC) sont volontairement tres detailles pour servir de references centrales.

## Mermaid - diagnostic rapide

Si un diagramme apparait puis disparait dans VS Code:

1. Ouvrir les Settings et verifier `Markdown: Mermaid Enabled`.
2. Redemarrer la fenetre VS Code (`Developer: Reload Window`).
3. Verifier qu'un seul preview Markdown est ouvert.
4. Eviter les labels Mermaid complexes (HTML, syntaxes exotiques).
5. Conserver une directive d'init standard dans chaque bloc Mermaid.

Tous les chapitres de `book/` utilisent maintenant une directive Mermaid stable:

`%%{init: {"theme": "neutral", "securityLevel": "loose"}}%%`
