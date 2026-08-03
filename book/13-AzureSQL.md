# Azure SQL

## Ce que tu vas apprendre
- Les 3 saveurs: **SQL Database**, **SQL Managed Instance**, **SQL Server sur VM**.
- Les modeles de service **DTU vs vCore**, **Serverless** vs Provisioned.
- Auth **SQL** vs **Entra ID** (le futur) — comment se connecter en **Managed Identity** depuis une API .NET.
- Elastic Pool, geo-replication, backups.
- EF Core + Azure SQL en pratique.

## 1. Les 3 saveurs

| Option | Compatibilite SQL Server | Instance-level features | Cas |
|---|---|---|---|
| **Azure SQL Database** | 99% | Non (base unique) | Nouvelles apps PaaS |
| **Azure SQL Managed Instance** | 99.9% | Oui (SQL Agent, cross-DB queries) | Migration lift & shift |
| **SQL Server sur VM** | 100% | Oui | Besoin OS-level ou licence BYOL |

Regle: PaaS = **Azure SQL Database** par defaut.

## 2. Modeles de service

### DTU (legacy)
Blend fige de CPU/IO/RAM. Simple mais rigide (S0-S12, P1-P15).

### vCore (recommande)
Tu choisis vCPU, RAM, storage, hardware generation.

### Serverless (vCore)
- Auto-pause si inactif (paye seulement le stockage).
- Auto-resume + auto-scale sur demande.
- Latence de resume ~1-10s.

Cas: dev/staging, apps intermittentes.

### Hyperscale
Storage jusqu'a **100 TB**, backup instantane (page servers), lecture parallelisee, read replicas.
Cas: bases lourdes, mais tu paies plus cher.

## 3. Connexion depuis .NET

Nuget:
```
dotnet add package Microsoft.Data.SqlClient
dotnet add package Microsoft.EntityFrameworkCore.SqlServer
dotnet add package Azure.Identity
```

### 3.1 Connection string classique (SQL auth) — a eviter
```
Server=tcp:sql-app-prod.database.windows.net,1433;Database=orders;User Id=sqladmin;Password=xxx;
```

### 3.2 Managed Identity (recommande)

**Ton App Service** doit avoir une MI. Cote SQL, tu crees un contained user:
```sql
-- Connecte en Entra ID admin
CREATE USER [id-app-prod] FROM EXTERNAL PROVIDER;
ALTER ROLE db_datareader ADD MEMBER [id-app-prod];
ALTER ROLE db_datawriter ADD MEMBER [id-app-prod];
```

`id-app-prod` = nom de la User-Assigned MI. Pas de mot de passe.

Connection string en Entra ID:
```
Server=tcp:sql-app-prod.database.windows.net,1433;Database=orders;Authentication=Active Directory Default;
```

`Microsoft.Data.SqlClient` va utiliser `DefaultAzureCredential` implicitement.

Si User-Assigned MI, precise l'identite:
```
Server=tcp:...;Database=orders;Authentication=Active Directory Managed Identity;User Id=<mi-client-id>;
```

## 4. EF Core exemple complet

`Program.cs`:
```csharp
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddDbContext<OrdersDb>(opts =>
    opts.UseSqlServer(builder.Configuration.GetConnectionString("Sql"),
        sql => sql.EnableRetryOnFailure(maxRetryCount: 5)));

var app = builder.Build();

app.MapGet("/orders", async (OrdersDb db) =>
    await db.Orders.OrderByDescending(o => o.CreatedAt).Take(50).ToListAsync());

app.Run();

public class OrdersDb : DbContext
{
    public OrdersDb(DbContextOptions<OrdersDb> o) : base(o) { }
    public DbSet<Order> Orders => Set<Order>();
}
public record Order(Guid Id, string CustomerEmail, decimal Total, DateTime CreatedAt);
```

`appsettings.Production.json`:
```json
{
  "ConnectionStrings": {
    "Sql": "Server=tcp:sql-app-prod.database.windows.net,1433;Database=orders;Authentication=Active Directory Default;Encrypt=True;TrustServerCertificate=False;"
  }
}
```

`EnableRetryOnFailure` = retry sur les erreurs transient (thottling, failover). Obligatoire en cloud.

## 5. Terraform (SQL server + database + MI admin)

```hcl
resource "azurerm_mssql_server" "sql" {
  name                         = "sql-app-prod"
  resource_group_name          = azurerm_resource_group.rg.name
  location                     = azurerm_resource_group.rg.location
  version                      = "12.0"
  minimum_tls_version          = "1.2"
  administrator_login          = null
  administrator_login_password = null
  azuread_administrator {
    login_username = azurerm_user_assigned_identity.sql_admin.name
    object_id      = azurerm_user_assigned_identity.sql_admin.principal_id
    azuread_authentication_only = true
  }
}

resource "azurerm_mssql_database" "orders" {
  name         = "orders"
  server_id    = azurerm_mssql_server.sql.id
  sku_name     = "GP_S_Gen5_2"    # Serverless, 2 vCore
  min_capacity = 0.5
  auto_pause_delay_in_minutes = 60
  zone_redundant = true
}

resource "azurerm_mssql_firewall_rule" "allow_azure" {
  name             = "AllowAzureServices"
  server_id        = azurerm_mssql_server.sql.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}
```

En prod: `public_network_access_enabled = false` + Private Endpoint.

## 6. Perf: DTU, vCore, indexes, query store

- **Query Store** active par defaut: capte les top requetes lentes.
- **Automatic tuning**: force plans + cree indexes suggeres.
- Regarder DTU% / vCore% dans le portail. > 80% -> scale ou tune.
- **In-Memory OLTP** pour hot tables.
- **Read replicas** (business critical / hyperscale) pour distribuer les lectures.

## 7. Backups + geo-replication

| Feature | Defaut | Custom |
|---|---|---|
| **PITR** (point in time restore) | 7 jours | jusqu'a 35j |
| **LTR** (long-term retention) | Non | Weekly/monthly/yearly |
| **Geo-restore** | Auto vers region jumelle | RPO ~1h |
| **Active geo-replication** | Non | Up to 4 readable secondaries |
| **Auto-failover group** | Non | Failover transparent (endpoint DNS unique) |

Prod avec DR: **auto-failover group** + LTR.

## 8. Cas d'usage reels
1. **API .NET + EF Core** avec MI + connection string en KV reference.
2. **Multi-tenant SaaS** avec un DB par tenant + Elastic Pool.
3. **Analytique en aval**: geo-replica read-only pour BI.
4. **Migration on-prem**: Data Migration Service -> Managed Instance.

## 9. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `Login failed for user '<token-identified principal>'` | User Entra ID pas cree en SQL | `CREATE USER FROM EXTERNAL PROVIDER` |
| `40613 database not currently available` | Failover en cours | Retry policy EF Core |
| `40501 service busy` | Throttling DTU | Scale up ou optimiser |
| Serverless lent au reveil | Auto-pause | Reduire `auto_pause_delay` ou passer provisioned |
| SQL admin en clair dans Terraform | Anti-pattern | Utiliser Entra ID authentication only |
| Public network open sur `0.0.0.0/0` | Regle firewall trop large | Private Endpoint |

## 10. Bonnes pratiques
- **Entra ID authentication only** (pas de sql admin permanent).
- Managed Identity depuis App/Function.
- Zone redundant en prod.
- Auto-failover group pour DR.
- `EnableRetryOnFailure` cote EF Core.
- Query Store on + tuning.
- Backups LTR selon compliance.
- Private Endpoint + block public network.
- Never store secrets in migrations.

## 11. Exercices
1. Deploie une DB serverless GP_S_Gen5_2 avec Entra admin only.
2. Cree une API .NET + EF Core qui s'y connecte via MI.
3. Ajoute un contained user pour la MI + roles `db_datareader/writer`.
4. Ajoute retry EF Core et simule une deconnexion (redemarrer la DB).
5. Bonus: mets un Private Endpoint + auto-failover group vers North Europe.








