# Production Readiness Checklist

## Ce que tu vas apprendre
- Une checklist concrete pour passer un service .NET en production sur Azure.
- Les criteres non negociables (securite, observabilite, DR).
- Comment structurer une revue "go / no-go" en equipe.
- Adapter la checklist selon la criticite du service.

## 1. A quoi sert cette checklist
Un service en prod n'est pas juste "code deploye qui repond 200". C'est un service:
- observable,
- resilient,
- securise,
- documente,
- exploitable par une equipe.

Cette checklist est le filet de securite avant un go-live. On l'utilise en revue avec devs, SRE, security, product.

Regle: chaque case cochee doit pointer vers une preuve (dashboard, runbook, doc, test).

## 2. Architecture et code
- [ ] Diagramme d'archi a jour (composants, flux de donnees, dependances externes).
- [ ] Choix techniques justifies (SKU, region, quota).
- [ ] Configuration externalisee (App Configuration / Key Vault, pas de secret hardcode).
- [ ] Feature flags disponibles pour rollback rapide.
- [ ] Health endpoint `/healthz` distinguant liveness et readiness.
- [ ] Version affichee dans l'API (`/version` ou header).

## 3. Securite
- [ ] Managed Identity utilisee partout (pas de client secret dans le code).
- [ ] Key Vault avec soft-delete + purge protection.
- [ ] TLS 1.2 minimum, HTTPS only.
- [ ] Private Endpoints pour data services critiques.
- [ ] RBAC least privilege revu (pas de Contributor generalise).
- [ ] Secrets et cles avec rotation planifiee.
- [ ] Threat model documente pour les surfaces exposees.
- [ ] Scan de dependances (Dependabot / GHAS / Snyk) actif.
- [ ] Defender for Cloud active sur la subscription.

## 4. Observabilite
- [ ] Application Insights configure (traces, metrics, logs).
- [ ] Correlation IDs entre services.
- [ ] Log Analytics workspace centralise, retention definie.
- [ ] Dashboards par service (latence, erreurs, saturation).
- [ ] Alertes sur SLOs (pas juste des metriques bruts).
- [ ] Runbook associe a chaque alerte.

Exemple SLO API:
- Dispo mensuelle: 99.9%.
- Latence p95 < 400 ms.
- Erreurs 5xx < 0.1%.

## 5. Fiabilite et scalabilite
- [ ] Test de charge represantif (k6 / JMeter / Azure Load Testing).
- [ ] Autoscale configure et teste.
- [ ] Timeouts, retries, circuit breakers (Polly).
- [ ] Idempotence des endpoints critiques.
- [ ] Backpressure / rate limiting cote entrant (API Management, App Gateway).
- [ ] Test de resilience: killer une instance -> service tient.

## 6. Data
- [ ] Backups actifs, restauration testee au moins une fois.
- [ ] PITR active (Azure SQL / Cosmos).
- [ ] Migrations reversible (feature flag + code compatible n-1).
- [ ] Retention / purge conforme RGPD.
- [ ] Encryption at rest + in transit.

## 7. Deploiement
- [ ] Pipeline CI/CD reproduit sur 3 envs minimum (dev / test / prod).
- [ ] IaC (Bicep ou Terraform) versionne, revue en PR.
- [ ] Deploy blue / green ou slots.
- [ ] Rollback documente et teste (< 5 min).
- [ ] Approvals obligatoires sur prod.
- [ ] Change freeze pour periodes sensibles.

## 8. DR et continuite
- [ ] RTO / RPO definis avec le metier.
- [ ] Strategy DR documentee (backup / pilot light / active-passive / active-active).
- [ ] Game day realise dans les 6 derniers mois.
- [ ] Region secondaire deployable en < RTO.

## 9. Cout et FinOps
- [ ] Tagging complet (`env`, `owner`, `costcenter`, `app`).
- [ ] Budget + alertes configures.
- [ ] Right-sizing revu apres 2 semaines de trafic reel.
- [ ] Log Analytics volume maitrise.
- [ ] Reservations envisagees si baseline stable > 6 mois.

## 10. Operabilite
- [ ] Runbook operatoire (comment redemarrer, diagnostiquer, escalader).
- [ ] Rotation d'astreinte definie.
- [ ] Contact d'equipe visible (Teams, email, page d'astreinte).
- [ ] Post-mortem template pret.
- [ ] Documentation utilisateur (API contracts, changelog).

## 11. Compliance et legal
- [ ] Donnees personnelles identifiees (RGPD).
- [ ] Residence des donnees respectee (region autorisee).
- [ ] Audit logs actives (Activity Log, Diagnostic Settings).
- [ ] Politiques Azure appliquees.

## 12. Go / No-go
La reunion go / no-go doit repondre a 3 questions:
1. Que se passe-t-il si ca casse a 3h du matin ?
2. Comment on rollback en moins de 5 minutes ?
3. Qui est responsable de ce service et joignable ?

Si une reponse manque, ce n'est pas prod ready.

## 13. Adapter selon la criticite

| Criticite | Ce qui est obligatoire |
|---|---|
| Interne / faible | Sections 2, 3, 4, 7, 10 |
| Standard | Sections 2 a 10 |
| Critique / expose | Toutes les sections + game day + threat model detaille |

## 14. Cas d'usage reels
1. API interne: checklist light, revue en fin de sprint.
2. API B2B: checklist standard, revue avec SRE et security.
3. E-commerce grand public: checklist complete + audit externe.

## 15. Exercices
1. Fais passer un service que tu connais dans cette checklist. Note les manques.
2. Redige un runbook d'une page pour l'un de ces services.
3. Definis 3 SLOs concrets pour ce service.
4. Ecris un template de post-mortem d'une page.
5. Bonus: organise une revue go / no-go simulee avec ton equipe.
