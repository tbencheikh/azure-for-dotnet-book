# Preface

## Pour qui
Ce livre s'adresse a un **dev .NET** qui veut apprendre **comment marche Azure en pratique**, avec un focus sur:
- API .NET (App Service / Function App / AKS),
- Terraform + Bicep pour l'infra,
- Kubernetes (AKS) pour les workloads containerises,
- Identite (Entra ID, Managed Identity, SSO).

## Pre-requis
- Connaissance de C# et ASP.NET Core.
- Notions de Git et CI/CD.
- Compte Azure gratuit (200$ credit) OU acces a une sandbox.

## Comment lire ce livre

1. **Lecture lineaire** recommandee pour les chapitres 1-8 (bases).
2. Ensuite, **piocher par besoin** dans les chapitres services.
3. Chaque chapitre suit la meme structure:
   - **Ce que tu vas apprendre**
   - **Schema / modele mental**
   - **Concepts cles**
   - **Code C# / IaC**
   - **Cas d'usage reels**
   - **Erreurs frequentes**
   - **Bonnes pratiques**
   - **Exercices**

## Le fil rouge du livre

Une **app cible unique** revient au fil des chapitres:

> **"Orders"**: un SPA React + API .NET + Function App qui envoie des events via Service Bus + Storage pour les factures + Azure SQL pour la persistence + Key Vault pour les secrets, deploye via GitHub Actions + Terraform sur App Service et AKS.

Le chap. 26 assemble tout, les chapitres precedents expliquent chaque brique.

## Conventions

- Toutes les commandes CLI sont en `bash`. Sous Windows, utilise WSL, PowerShell ou Cloud Shell.
- Le code C# cible **.NET 9**.
- Les diagrammes sont en **ASCII** (compatibles avec tous les rendus Markdown).
- Slides Marp disponibles dans `slides/generated/` (voir `slides/README.md`).

## Comment executer les exemples

1. Cloner le repo.
2. `az login` et selectionner ta subscription.
3. Pour chaque chapitre, les scripts / manifests sont dans `labs/` et `samples/` (a venir).

## Contribuer

PRs bienvenues:
- Fautes: PR direct.
- Ameliorations chapitres: ouvrir une issue avant.
- Nouveaux exemples C# / Terraform: `samples/` ou `labs/`.

## Objectif

A la fin, tu dois pouvoir:
1. Concevoir une architecture Azure pour une app .NET.
2. La deployer en IaC (Terraform ou Bicep).
3. Configurer identite + securite + observabilite.
4. Livrer via GH Actions ou Azure DevOps avec OIDC.
5. Diagnostiquer les problemes classiques en prod.

Bonne lecture.








