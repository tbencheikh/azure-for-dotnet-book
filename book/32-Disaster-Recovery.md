# Disaster Recovery

## Ce que tu vas apprendre
- Definitions cles: **RTO**, **RPO**, HA vs DR.
- Strategies Azure: multi-zone, multi-region, backup, replication.
- Patterns actifs / passifs (active-passive, active-active, pilot light).
- Tester un plan DR (game day) sans casser la production.
- Choisir la bonne strategie selon le budget et la criticite.

## 1. Vocabulaire
- **RTO (Recovery Time Objective)**: temps max pour remonter le service apres incident.
- **RPO (Recovery Point Objective)**: quantite max de donnees qu'on accepte de perdre.
- **HA (High Availability)**: rester dispo malgre pannes locales (zone, node). Interne a une region.
- **DR (Disaster Recovery)**: survivre a la perte d'une region entiere.

Regle: **HA != DR**. Un cluster multi-zone ne protege pas d'un incident regional.

Exemple concret:
| Application | RTO | RPO | Strategie |
|---|---|---|---|
| Blog interne | 24h | 24h | Backup nightly |
| API metier | 1h | 15 min | Multi-zone + geo-backup |
| E-commerce | 5 min | 1 min | Multi-region actif-passif |
| Trading | < 30s | 0 | Multi-region actif-actif |

## 2. Briques Azure

### 2.1 Compute
- **App Service**: slots + geo-replication via Front Door.
- **AKS**: multi-zone + optionnellement un cluster secondaire dans une autre region.
- **VM**: Availability Zones + Azure Site Recovery pour replication cross-region.
- **Functions**: stateless, redeploiement rapide dans une autre region.

### 2.2 Data
- **Azure SQL**:
  - Zone redundant (HA).
  - Geo-replication / Failover Group (DR).
  - PITR (Point-in-Time Restore).
- **Cosmos DB**: multi-region writes ou multi-region reads.
- **Storage**:
  - LRS (une zone), ZRS (multi-zone), GRS / RA-GRS / GZRS (multi-region).
- **Key Vault**: soft-delete + purge protection + geo-redundant automatique.

### 2.3 Reseau
- **Azure Front Door / Traffic Manager**: routing global avec failover DNS ou anycast.
- **VNet peering / VPN**: prevoir un lien avec la region secondaire.
- **Private DNS**: repliquer les zones dans la region secondaire.

## 3. Patterns DR

### 3.1 Backup and restore (le moins cher)
- Backups reguliers vers Recovery Services Vault ou Storage geo-redondant.
- RTO / RPO eleves (heures a jours).
- Convient a du dev / test / apps peu critiques.

### 3.2 Pilot light
- Region secondaire avec le minimum: DB replique, config, IaC pret.
- Compute demarre a la demande.
- RTO moyen (dizaines de minutes), cout modere.

### 3.3 Warm standby
- Region secondaire deja en marche mais dimensionnee plus petit.
- Bascule via Front Door + scale-up.
- RTO court (< 15 min), cout plus eleve.

### 3.4 Active-active multi-region
- Deux regions en production simultanement.
- Ecritures gerees via Cosmos multi-master ou SQL avec sharding.
- RTO quasi nul, cout eleve, complexite forte.

## 4. Exemple: API .NET actif-passif

Ingredients:
- App Service prod dans `francecentral` + prod-passif dans `northeurope`.
- Azure SQL avec Failover Group entre les 2 regions.
- Storage GZRS.
- Front Door en front avec health probe.

Sequence de failover:
1. Health probe Front Door detecte l'indisponibilite region primaire.
2. Front Door route le trafic vers l'App Service secondaire.
3. SQL Failover Group bascule le listener vers le secondaire.
4. App Service secondaire scale-up si besoin.
5. Post-mortem: cause + retour region primaire quand stable.

Snippet Front Door (Bicep partiel):
```bicep
resource fd 'Microsoft.Cdn/profiles@2023-05-01' = {
  name: 'fd-app-global'
  location: 'Global'
  sku: { name: 'Standard_AzureFrontDoor' }
}
```

## 5. Tester le DR (game day)
Un plan DR non teste = pas de plan DR.

Etapes:
1. Definir un scenario (perte region primaire).
2. Prevenir les stakeholders.
3. Basculer sur secondaire en environnement pre-prod.
4. Mesurer RTO / RPO reels.
5. Documenter les ecarts + corriger.

Frequence: au moins 1 fois par an, ideal 1 fois par trimestre pour apps critiques.

## 6. Erreurs frequentes
- Confondre HA et DR.
- Repliquer la data mais oublier la config / secrets / DNS.
- Ne jamais tester la bascule.
- Ignorer les couts d'egress inter-region.
- Oublier la region secondaire dans les pipelines de deploy (drift de config).

## 7. Bonnes pratiques
- Definir RTO / RPO par application, valides par le metier.
- IaC identique sur les 2 regions (Bicep / Terraform).
- Secrets et config synchronises (Key Vault, App Configuration).
- Health checks realistes cote applicatif (pas juste 200 OK).
- Runbook clair + rotation des astreintes.
- Automatiser autant que possible la bascule.

## 8. Cas d'usage reels
1. Startup SaaS: backup GRS + IaC + restore documente.
2. Banque: multi-region actif-passif + game day trimestriel.
3. E-commerce global: Cosmos DB multi-region + Front Door + AKS multi-region.

## 9. Exercices
1. Definis RTO / RPO pour une application que tu connais.
2. Configure un Failover Group Azure SQL entre 2 regions.
3. Deploie une meme app dans 2 regions avec Front Door devant.
4. Simule une perte de region: coupe une App Service, observe la bascule.
5. Bonus: ecris un runbook DR d'une page pour ton equipe.
