# Security (defense en profondeur)

## Ce que tu vas apprendre
- Les **6 couches** de securite Azure a maitriser (Identity, Network, Data, App, Host, Governance).
- Comment appliquer **Zero Trust** concretement pour une app .NET + AKS.
- Les services Azure specifiques securite: **Defender for Cloud**, **Sentinel**, **Front Door WAF**.
- La checklist de securite d'une app en prod.

## 1. Pyramide de la securite Azure

```text
                    +---------------------+
                    |    Governance       |  Policy, PIM, Access Reviews
                    +---------------------+
                    |     Identity        |  Entra ID, MFA, Conditional Access
                    +---------------------+
                    |     Network         |  NSG, WAF, Private Endpoint, DDoS
                    +---------------------+
                    |     Application     |  OWASP, auth, secret mgmt
                    +---------------------+
                    |       Data          |  TDE, CMK, Always Encrypted, backup
                    +---------------------+
                    |       Host          |  VM patching, container scanning
                    +---------------------+
```

Regle: **une seule couche ne suffit pas**. Une faille sur une = les autres doivent tenir.

## 2. Zero Trust en pratique

Trois principes:
1. **Verify explicitly** -> auth toujours, meme depuis le VNet.
2. **Least privilege** -> RBAC scope minimal, PIM just-in-time.
3. **Assume breach** -> segmentation, logs, detection.

Traduction concrete pour une app .NET:
- API expose derriere **Front Door + WAF** (pas d'IP publique directe).
- App Service en **VNet integration + Private Endpoint** vers SQL/KV/Storage.
- **Managed Identity** partout, aucun secret.
- **Entra ID** pour auth user + app-to-app.
- Logs -> Log Analytics -> Sentinel.

## 3. Les couches en detail

### 3.1 Identity
- MFA obligatoire pour tous les comptes.
- **Conditional Access**: bloquer les logins hors regions attendues.
- **PIM** pour tous les roles admins (Owner, Contributor).
- Break-glass accounts: 2 comptes hors MFA/CA avec mots de passe longs, en KV physique.

### 3.2 Network
- **NSG** minimum sur chaque subnet.
- **Private Endpoints** pour PaaS (SQL, KV, Storage, ACR).
- **Azure Firewall** ou NVA en hub pour l'egress.
- **DDoS Protection Standard** sur les VNets publics.
- **Front Door / App Gateway + WAF** devant les apps web.

### 3.3 Application
- OWASP Top 10: input validation, SQL param, output encoding.
- Auth via **Entra ID + Microsoft.Identity.Web** (chap. 33).
- Anti-forgery, CORS restreint, security headers (`X-Content-Type-Options`, CSP).
- Dependency scanning (`dotnet list package --vulnerable`, GitHub Dependabot).

Exemple headers ASP.NET Core:
```csharp
app.Use(async (ctx, next) =>
{
    ctx.Response.Headers["X-Content-Type-Options"] = "nosniff";
    ctx.Response.Headers["X-Frame-Options"] = "DENY";
    ctx.Response.Headers["Referrer-Policy"] = "no-referrer";
    ctx.Response.Headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains";
    await next();
});
```

### 3.4 Data
- **TDE** (Transparent Data Encryption) sur SQL: active par defaut.
- **Customer Managed Keys** (CMK) via Key Vault pour les workloads sensibles.
- **Always Encrypted** pour les colonnes PII (chiffrement cote client).
- Backups automatiques + tests de restauration.
- Storage: HTTPS only, TLS 1.2 min, **Infrastructure encryption** activee.

### 3.5 Host
- App Service: **Runtime patchee par Microsoft**, tu maintiens seulement le framework .NET.
- AKS: node image auto-upgrade, cluster auto-upgrade, image scanning (Defender).
- VMs (si vraiment necessaire): Update Manager + Defender Vulnerability Assessment.

### 3.6 Governance
- **Azure Policy** pour empecher les mauvaises configs (voir chap. 28).
- **Access Reviews** trimestrielles.
- Tagging obligatoire (`env`, `owner`, `costcenter`).
- Landing Zones pour standardiser (voir chap. 29).

## 4. Services Azure securite

| Service | Role |
|---|---|
| **Defender for Cloud** | Recommandations + score securite + threat detection multi-services |
| **Defender for Servers/SQL/Storage/Containers/KV** | Plans specifiques (souvent payants) avec detection avancee |
| **Sentinel** | SIEM: correlation logs, hunting, playbooks |
| **Front Door WAF / App Gateway WAF** | OWASP rules + custom rules devant les apps web |
| **DDoS Protection Standard** | Protection L3/L4 sur les IPs publiques |
| **Purview** | Data governance + classification donnees sensibles |

## 5. Checklist "app .NET en prod"

- [ ] MFA + Conditional Access sur tous les acces admin.
- [ ] Aucun compte admin permanent (PIM only).
- [ ] Managed Identity sur tous les workloads.
- [ ] Zero secret dans le code / config / pipeline.
- [ ] Key Vault en RBAC + purge protection.
- [ ] Private Endpoints sur SQL, KV, Storage.
- [ ] App Service en VNet integration.
- [ ] Front Door + WAF devant les APIs publiques.
- [ ] HTTPS only, TLS 1.2 min.
- [ ] Security headers configures.
- [ ] Logs -> Log Analytics avec retention 90j+.
- [ ] Defender for Cloud active + score > 80%.
- [ ] Backups tests au moins 1x/trimestre.
- [ ] Runbook incident + IR playbook Sentinel.

## 6. Erreurs frequentes
| Erreur | Impact | Fix |
|---|---|---|
| Comptes admin permanents | Compromise = escalation totale | PIM + revues |
| SQL public + credentials en clair | Data breach classique | Private Endpoint + Entra ID auth |
| Storage `AllowBlobPublicAccess=true` | Fuite de donnees | Desactiver au niveau compte |
| KV en Access Policies avec grants larges | Difficile a auditer | RBAC + scope granulaire |
| Pas de WAF | Injection, XSS non filtres | Front Door / App Gateway + OWASP rules |
| Logs sur 7j seulement | Impossible d'investiguer un incident | 90j+ archives longues |

## 7. Bonnes pratiques
- Threat model avant de coder (STRIDE).
- Fail-secure: si l'auth service tombe, l'app **refuse** (pas "autorise par defaut").
- Rotation reguliere des cles/certs (max 90j).
- Chaos security: casser volontairement pour tester la resilience.
- **Landing Zone** avec securite integree des le depart (voir chap. 29).

## 8. Exercices
1. Fais un threat model STRIDE pour une API .NET + SPA React + SQL.
2. Deploie l'API en App Service + VNet integration + Private Endpoint vers SQL.
3. Ajoute Front Door + WAF avec les 10 regles OWASP core.
4. Active Defender for App Service et Defender for SQL. Analyse les recommandations.
5. Bonus: configure Sentinel avec un playbook "block IP" sur alerte WAF.








