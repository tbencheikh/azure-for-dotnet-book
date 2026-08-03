# Entra ID and Identity Governance

## Ce que tu vas apprendre
- La difference entre **Tenant**, **Directory**, **Subscription**.
- Ce qu'est une **App Registration** vs **Enterprise Application** (Service Principal).
- Les 3 concepts qui font tout **SSO / OAuth2 / OIDC**: **redirect URI, scope, permissions**.
- Comment brancher **Microsoft.Identity.Web** sur une API .NET pour du SSO Entra ID.
- Les patterns d'auth: **user login (Auth Code + PKCE)**, **API-to-API (client credentials)**, **on-behalf-of (OBO)**.

## 1. Tenant, Directory, Subscription

```text
+--------------------------- TENANT Entra ID (contoso.onmicrosoft.com) ---------------------------+
|                                                                                                 |
|  Users, Groups, App Registrations, Service Principals                                           |
|                                                                                                 |
|  +------------------ Subscription A ------------------+    +------- Subscription B -------+     |
|  |  Resource Groups, Ressources Azure                 |    |  Resource Groups             |     |
|  +----------------------------------------------------+    +------------------------------+     |
+-------------------------------------------------------------------------------------------------+
```

- **Tenant** = ton annuaire Entra ID (les identites).
- **Subscription** = ce que tu payes (les ressources Azure).
- Un tenant peut avoir **N subscriptions**. Une subscription appartient a **un seul tenant**.

## 2. App Registration vs Enterprise Application

C'est LE concept qui perd tout le monde.

| Objet | Ou | Role |
|---|---|---|
| **App Registration** | Onglet "App registrations" | Le **modele** de l'app: client id, redirect URI, permissions demandees, secrets/certs |
| **Enterprise Application** | Onglet "Enterprise applications" | L'**instance** de l'app dans le tenant: Service Principal, users/groupes assignes, consentement |

Quand tu cree une App Registration:
- Un **Application (client) ID** est genere -> global a l'app.
- Un **Service Principal** est cree dans **chaque tenant** ou l'app est consentie -> c'est l'Enterprise Application.

En multi-tenant SaaS: 1 App Registration cote editeur, N Service Principals cote clients.

## 3. Redirect URI, Scope, Permissions

### Redirect URI
L'URL vers laquelle Entra ID renvoie l'utilisateur **apres** authentification, avec le code d'autorisation.

Regles:
- Doit etre **HTTPS** (sauf `http://localhost` en dev).
- Doit correspondre **exactement** a ce qui est envoye par le client (case-sensitive, avec/sans slash final).
- Types possibles: **Web** (server-side, code flow), **SPA** (Auth Code + PKCE), **Public client / native** (mobile, CLI).

Exemples:
- API .NET sur App Service: `https://api-prod.azurewebsites.net/signin-oidc`
- SPA React: `https://app.contoso.com/auth/callback`
- Dev local: `http://localhost:5001/signin-oidc`

### Scope
Ce que l'app **demande** de pouvoir faire. Format: `<resource-uri>/<scope-name>`.

- Microsoft Graph: `https://graph.microsoft.com/User.Read`, `Mail.Send`, ...
- Ton API custom: `api://<client-id>/access_as_user`
- OpenID (identite): `openid`, `profile`, `email`, `offline_access` (pour refresh token)

### Permissions
Deux types dans l'App Registration:

| Type | Qui consent | Token | Cas d'usage |
|---|---|---|---|
| **Delegated** | L'utilisateur (ou admin) | Contient `oid` de l'user + `scp` | App agit **au nom** de l'user |
| **Application** | Admin uniquement | Contient `roles`, pas d'`oid` user | Daemon, job, service-to-service |

Regle: si ton code tourne **sans user connecte** (Function timer, worker), c'est **Application permission** + client credentials.

## 4. Les 3 flows OAuth2 a connaitre

### 4.1 Authorization Code + PKCE (SPA / Web app)
```text
Browser         SPA React           Entra ID              API
   |                |                   |                  |
   | 1. click login |                   |                  |
   |--------------->|                   |                  |
   |                | 2. redirect /authorize?code+PKCE     |
   |<-------------------------->|                          |
   | 3. login + consent           |                        |
   |----------------------------->|                        |
   |<--- 4. redirect /callback?code ---|                   |
   |                | 5. POST /token (code + verifier)    |
   |                |------------------>|                  |
   |                |<-- 6. access_token + id_token ----   |
   |                | 7. GET /api Bearer <token>          |
   |                |----------------------------------->  |
   |                |            8. valide le JWT ---> Entra keys
```

### 4.2 Client Credentials (service-to-service)
```text
Worker/Function     Entra ID              API
     |                  |                   |
     | 1. POST /token   |                   |
     |    grant_type=client_credentials     |
     |    client_id + secret/cert           |
     |----------------->|                   |
     |<-- 2. access_token (Application) --  |
     | 3. GET /api Bearer <token>           |
     |------------------------------------->|
```
Pas d'user. C'est ce que fait une Function App **avec Managed Identity** vers une autre API.

### 4.3 On-Behalf-Of (API appelle une autre API pour l'user)
```text
User -> SPA -> API1 (token A) --OBO--> API2 (token B pour le meme user)
```
API1 echange le token de l'user contre un nouveau token pour API2. Utile quand ton API appelle Graph pour l'user.

## 5. SSO Entra ID sur une API .NET (code reel)

Nuget:
```
dotnet add package Microsoft.Identity.Web
```

`appsettings.json`:
```json
{
  "AzureAd": {
    "Instance": "https://login.microsoftonline.com/",
    "TenantId": "<tenant-guid>",
    "ClientId": "<api-client-id>",
    "Audience": "api://<api-client-id>"
  }
}
```

`Program.cs`:
```csharp
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Identity.Web;

var builder = WebApplication.CreateBuilder(args);

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddMicrosoftIdentityWebApi(builder.Configuration.GetSection("AzureAd"));

builder.Services.AddAuthorization(options =>
{
    // Exige le scope "access_as_user" dans le token
    options.AddPolicy("ApiScope", policy =>
        policy.RequireAuthenticatedUser()
              .RequireClaim("scp", "access_as_user"));
});

builder.Services.AddControllers();
var app = builder.Build();

app.UseAuthentication();
app.UseAuthorization();
app.MapControllers().RequireAuthorization("ApiScope");
app.Run();
```

Un controller qui lit l'user:
```csharp
[ApiController]
[Route("me")]
public class MeController : ControllerBase
{
    [HttpGet]
    public IActionResult Get()
    {
        var userId = User.FindFirst("oid")?.Value; // Object ID de l'user Entra ID
        var name   = User.Identity?.Name;
        return Ok(new { userId, name });
    }
}
```

## 6. Le SPA React qui appelle l'API (MSAL.js)
```js
import { PublicClientApplication } from "@azure/msal-browser";

const pca = new PublicClientApplication({
  auth: {
    clientId: "<spa-client-id>",
    authority: "https://login.microsoftonline.com/<tenant-id>",
    redirectUri: "https://app.contoso.com/auth/callback"
  }
});

async function callApi() {
  const account = pca.getAllAccounts()[0];
  const res = await pca.acquireTokenSilent({
    account,
    scopes: ["api://<api-client-id>/access_as_user"]
  });
  const r = await fetch("https://api.contoso.com/me", {
    headers: { Authorization: `Bearer ${res.accessToken}` }
  });
  return r.json();
}
```

Cote Entra ID:
- App Registration **SPA** avec redirect URI `https://app.contoso.com/auth/callback`.
- Onglet "API permissions" -> **Add permission** -> "My APIs" -> l'API .NET -> `access_as_user`.
- Onglet "Expose an API" cote API: definir le scope `access_as_user`.

## 7. Identity Governance (le cote "gouvernance")

Fonctions Entra ID Premium P2 utiles en entreprise:

| Feature | Ce que ca fait |
|---|---|
| **PIM (Privileged Identity Management)** | Roles Azure/Entra activables en **just-in-time** avec approbation, MFA, duree limitee |
| **Access Reviews** | Revues periodiques des acces (groupes, apps, roles) avec approbation manager |
| **Conditional Access** | Regles: `si location hors pays ET pas MFA -> block` |
| **Entitlement Management** | Access packages: bundle roles + apps + groupes, avec workflow d'approbation |
| **Identity Protection** | Detection de risques (impossible travel, leaked credentials) |

Regle d'or: **jamais d'admin permanent**. Tout admin passe par PIM avec activation temporaire.

## 8. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `AADSTS50011 redirect URI mismatch` | URL differente entre client et App Registration | Copier-coller exact, attention au `/` final |
| `AADSTS65001 consent required` | Permission non consentie | Admin consent dans le portail |
| Token contient `roles` mais pas `scp` | Application permission au lieu de Delegated | Verifier le type de permission |
| Token valide mais 401 sur l'API | Audience du token != audience attendue par l'API | Verifier `aud` = `api://<client-id>` |
| SPA en erreur CORS sur `/token` | Utilise flow Web au lieu de SPA | Redirect URI configure en type **SPA**, pas **Web** |
| Ca marche en dev, pas en prod | Redirect URI de prod pas ajoute | Ajouter toutes les URIs (dev + staging + prod) |

## 9. Bonnes pratiques
- **Un App Registration par environnement** (`api-dev`, `api-prod`) pour isoler les secrets et permissions.
- **Certificats plutot que secrets** pour les client credentials (rotation plus simple, moins de fuites).
- **PKCE partout**, meme pour les Web apps si possible.
- Duree de vie du token courte, refresh token pour les user apps.
- **Conditional Access** obligatoire sur les apps sensibles (MFA, device compliance).
- Nommer les scopes lisibles: `access_as_user`, `orders.read`, `orders.write`.

## 10. Exercices
1. Cree une App Registration pour une API .NET, expose un scope `access_as_user`.
2. Cree une deuxieme App Registration SPA, ajoute la permission Delegated vers l'API.
3. Code l'API avec `Microsoft.Identity.Web`, le SPA avec MSAL.js. Verifie que le token contient bien `scp: access_as_user`.
4. Ajoute une Function App qui appelle la meme API avec **Client Credentials** + Application permission `access_as_app`.
5. Bonus: active PIM sur ton compte, retire tes roles permanents, active-les just-in-time.








