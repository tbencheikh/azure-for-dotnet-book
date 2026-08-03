# FinOps and Governance Operating Model

## Ce que tu vas apprendre
- Ce qu'est FinOps et pourquoi ce n'est pas juste "faire moins cher".
- Comment articuler FinOps + Governance + Security.
- Les roles impliques (Product, Tech, Finance, SRE, Platform).
- Les phases FinOps: Inform, Optimize, Operate.
- Un modele operationnel realiste pour une equipe .NET / plateforme Azure.

## 1. Definitions
- **FinOps**: pratique culturelle et technique qui aligne finance, tech et metier autour du cout du cloud. Ce n'est pas un outil, c'est un mode de fonctionnement.
- **Governance**: regles et controles pour garantir securite, conformite, standards.
- **Operating model**: qui fait quoi, quand, avec quels outils.

FinOps sans governance = anarchie tarifee. Governance sans FinOps = frein sans visibilite. Les deux se completent.

## 2. Les 3 phases FinOps (framework FinOps Foundation)

### 2.1 Inform (visibilite)
Objectif: comprendre ce qu'on depense et pourquoi.
- Tagging obligatoire et coherent.
- Cost Management dashboards par equipe / produit / env.
- Allocation showback / chargeback vers les cost centers.
- Prevision (forecast) mensuelle.

### 2.2 Optimize
Objectif: reduire le cout sans casser la valeur.
- Right-sizing App Service Plans, VM, Cosmos DB.
- Reservations et Savings Plans sur la baseline stable.
- Storage lifecycle, Log Analytics tuning.
- Auto-shutdown dev / test.

### 2.3 Operate
Objectif: rendre l'optimisation continue.
- KPIs stables (cout / user, cout / transaction).
- Revue mensuelle FinOps.
- Politiques Azure pour empecher les derives (SKU trop chers, regions non autorisees).
- Integration dans les pipelines CI/CD (cost checks).

## 3. Roles et responsabilites

| Role | Responsabilite |
|---|---|
| Platform / Cloud team | Standards, landing zones, policies, tags |
| Product / Dev team | Choix techniques, right-sizing, tests, ownership du cout de leur app |
| Finance | Budget, forecast, allocation, negociation EA |
| FinOps lead | Anime la pratique, produit les dashboards, forme les equipes |
| Security / GRC | Conformite, controles obligatoires |
| SRE | Performance / disponibilite / cout runtime |

Un anti-pattern classique: la finance envoie un email "reduisez les couts" sans donner la data. Le FinOps lead doit fournir la vision aux equipes qui ont la main sur le code.

## 4. Governance Azure concrete
- **Management Groups** hierarchie: tenant -> platform -> workloads -> env.
- **Policies** obligatoires: tags requis, regions autorisees, SKU restreints, HTTPS obligatoire, TLS 1.2 minimum.
- **Blueprints / Landing Zones**: setup RG standardises.
- **RBAC** aligne sur les equipes produit + platform.
- **Cost policies**: budgets automatiques a la creation d'un environnement.

Exemple: policy qui refuse la creation d'une VM sans tag `owner` et `env`.
```json
{
  "if": {
    "allOf": [
      { "field": "type", "equals": "Microsoft.Compute/virtualMachines" },
      {
        "anyOf": [
          { "field": "tags['owner']", "exists": "false" },
          { "field": "tags['env']", "exists": "false" }
        ]
      }
    ]
  },
  "then": { "effect": "deny" }
}
```

## 5. Rituels recommandes
- **Daily**: alertes budget et anomalies (Slack / Teams).
- **Weekly (SRE / Platform)**: revue des top 10 couts + incidents.
- **Monthly (FinOps board)**: KPIs par produit + arbitrages.
- **Quarterly (Direction)**: reservations, savings plans, roadmap.

## 6. Outils
- Azure Cost Management (natif, gratuit).
- Azure Advisor (recommandations).
- Resource Graph pour requetes cross-tenant.
- Outils tiers (CloudHealth, Apptio, Vantage, Finout) si echelle > 100 abonnements.
- Alertes budget -> Action Group -> Logic App / Function pour reponse automatique.

## 7. KPIs FinOps utiles
- Cout mensuel par produit + tendance.
- Cout par utilisateur actif.
- % de ressources tagees correctement.
- % d'utilisation des reservations.
- Cout des envs non-prod / envs prod.
- Ecart forecast vs realise.

## 8. Erreurs frequentes
- Faire du FinOps "top-down" sans impliquer les devs.
- Racheter les memes reservations chaque annee sans revoir l'usage.
- Optimiser au detriment de la fiabilite (SKU trop bas).
- Ne pas industrialiser les tags -> impossible d'allouer.
- Confondre FinOps et cost cutting court terme.

## 9. Bonnes pratiques
- Commence petit: 1 KPI + 1 dashboard + 1 revue mensuelle.
- Rends les couts visibles aux devs en self-service.
- Automatiser: policies, budgets, alertes, cleanup.
- Recompenser les optimisations concretes (feedback loop).
- Documenter les choix couts / performance / fiabilite.

## 10. Cas d'usage reels
1. Startup: 1 personne FinOps a mi-temps, 1 dashboard partage.
2. PME: FinOps lead + platform team + revue mensuelle.
3. Grand groupe: FinOps board + tooling dedie + showback par BU.

## 11. Exercices
1. Ecris un standard de tagging (5 tags max) et publie-le.
2. Cree un dashboard Cost Management par equipe.
3. Ajoute une policy qui deny la creation sans tag `env`.
4. Definis 3 KPIs FinOps pour ton produit.
5. Bonus: organise une premiere revue FinOps mensuelle avec 3 slides.
