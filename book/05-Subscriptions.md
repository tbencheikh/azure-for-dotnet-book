# Subscriptions

## Ce que tu vas apprendre
- Types de subscriptions (EA, MCA, CSP, Pay-As-You-Go, Free).
- **Quotas** et limites, comment demander une augmentation.
- **Budgets** + **Cost Management**.
- Strategie multi-subscriptions (par env, par domaine, par unite legale).

## 1. Position dans la hierarchie

```text
Tenant Entra ID
 |-- Management Groups
     |-- Subscription (billing + isolation + quotas)
         |-- Resource Groups
```

Une subscription = **unite de facturation** + **conteneur de ressources** + **frontiere de quotas**.

## 2. Types (offer)

| Type | Cas |
|---|---|
| **Free / Student** | Test, credit limite |
| **Pay-As-You-Go** | Petit projet, PME |
| **EA** (Enterprise Agreement) | Grand groupe, contrat annuel |
| **MCA** (Microsoft Customer Agreement) | Nouveau standard, remplace EA |
| **CSP** | Passage par un partenaire |
| **Visual Studio** | Credits mensuel pour devs |

## 3. Quotas

Exemples:
- vCPUs par famille par region (ex: 10 vCPU DSv5 par region par defaut).
- Public IP par subscription.
- Storage accounts par subscription.

Verifier:
```bash
az vm list-usage --location francecentral -o table
```

Augmenter via ticket support (Quota request).

## 4. Cost Management + Budgets

```bash
az consumption usage list --start-date 2026-07-01 --end-date 2026-07-31 -o table
```

Budget alert:
- Seuil forecast > 80% -> email.
- Actuel > 100% -> Function App qui shutdown les VMs dev.

## 5. Strategie multi-subscriptions

Options courantes:

### Par environnement
```
- sub-prod-01
- sub-nonprod-01 (dev + staging)
- sub-sandbox
```
**Simple**, isole facturation prod / nonprod.

### Par domaine + env
```
- sub-orders-prod
- sub-orders-nonprod
- sub-catalog-prod
- sub-catalog-nonprod
```
Meilleure isolation quotas, plus complexe a operer.

### Landing Zone standard (chap. 29): plateforme + application subscriptions.

## 6. Tags et hierarchie de couts

Tags heritees / obligatoires via Policy pour cost split par `costcenter`, `owner`, `application`.

## 7. Cas d'usage reels
1. Startup: 1 sub Pay-As-You-Go + 3 RGs (dev/staging/prod).
2. PME: 2 subs (prod / nonprod), 5 RGs par domaine.
3. Grand groupe: MG + N subscriptions par unite metier + landing zone.

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| Deploy KO: quota vCPU | Quota par famille depasse | Ticket support ou changer famille |
| Facture surprise | Pas de budget alert | Configurer budgets + alerts |
| Ressources orphelines | Nettoyage manuel oublie | Tag TTL + Automation delete |
| Roles herites de MG donnent trop | Assignments a haut niveau | Scope au RG minimum |

## 9. Bonnes pratiques
- Multi-subs prod / nonprod min.
- Budgets avec alertes forecast 50/80/100%.
- Tags obligatoires via Policy.
- Quota monitoring dans Log Analytics.
- Cost reports mensuels partages avec les equipes.

## 10. Exercices
1. Liste tes subscriptions et leur type (`az account list`).
2. Regarde tes quotas vCPU (`az vm list-usage`).
3. Cree un budget alert 80% forecast.
4. Definis une strategie multi-subs pour un projet fictif.








