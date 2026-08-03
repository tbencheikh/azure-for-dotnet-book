# Azure Networking

## Ce que tu vas apprendre
- **VNet, Subnet, NSG, UDR** et le vocabulaire de base.
- **Private Endpoint** vs **Service Endpoint** — quand utiliser quoi.
- **Hub and Spoke**, **Azure Firewall**, **Bastion**, **VPN Gateway**, **ExpressRoute**.
- **Front Door** vs **Application Gateway** vs **Load Balancer**.
- **DNS prive** et resolution des Private Endpoints.

## 1. Vocabulaire

| Terme | Definition |
|---|---|
| **VNet** | Reseau isole. Range CIDR (ex: 10.0.0.0/16). |
| **Subnet** | Sous-reseau du VNet. Une ressource vit dans un subnet. |
| **NSG** (Network Security Group) | Firewall stateful L4 attache a subnet ou NIC. |
| **UDR** (User Defined Route) | Route personnalisee pour forcer trafic via NVA/Firewall. |
| **Peering** | Connexion VNet-VNet (privee, low latency). |
| **Private Endpoint** | Interface reseau privee dans ton VNet vers un PaaS. |
| **Service Endpoint** | Optimisation reseau (le PaaS reste public mais accepte seulement ton VNet). |
| **Private Link** | Le service Azure qui permet les Private Endpoints. |

## 2. Architecture Hub and Spoke (le standard entreprise)

```text
                          +-------------------------------------+
                          |         Hub VNet (10.0.0.0/16)      |
                          |                                     |
                          |  +-------------+  +--------------+  |
                          |  | Azure       |  |  VPN / ER    |  |
                          |  | Firewall    |  |  Gateway     |  |
                          |  +-------------+  +--------------+  |
                          |         |               |           |
                          |  +-------------+                    |
                          |  | Bastion     |                    |
                          |  +-------------+                    |
                          +-----|--------|----------------------+
                                | peering| peering
              +-----------------+        +-----------------+
              v                                            v
+---- Spoke Prod (10.1.0.0/16) ----+   +---- Spoke Dev (10.2.0.0/16) ----+
|  subnet-app  | subnet-data       |   |  subnet-app | subnet-data       |
|  App Service | SQL/KV/Storage    |   |  ...        |                    |
|  Priv Endpts |                    |   |                                  |
+----------------------------------+   +---------------------------------+
```

- **Hub** = services partages (Firewall, VPN, Bastion, DNS prive).
- **Spokes** = workloads (prod, dev, projet A, projet B).
- Peering + UDR force le trafic hors-VNet a passer par le Firewall du hub.

## 3. Private Endpoint vs Service Endpoint

| Feature | Private Endpoint | Service Endpoint |
|---|---|---|
| Objet | NIC dans ton subnet avec IP privee | Route optimisee vers le service public |
| Le service reste-t-il public ? | Non (avec `deny public network`) | Oui (mais restreint a ton VNet) |
| Cross-tenant / on-prem | Oui (ExpressRoute + DNS) | Non |
| Cout | Payant (par PE + trafic) | Gratuit |
| Verdict | **Standard en 2026** | Legacy |

Regle: **Private Endpoint** en prod entreprise, **partout**.

## 4. Front Door vs App Gateway vs Load Balancer

| Service | Layer | Global/Regional | Cas |
|---|---|---|---|
| **Front Door** | L7 | **Global (edge)** | Multi-region, WAF, CDN, path-based routing pour internet-facing |
| **Application Gateway** | L7 | Regional | WAF regional, SSL offload, path-based, VNet integrated |
| **Load Balancer** (Standard) | L4 | Regional (ou global) | TCP/UDP high-perf |
| **Traffic Manager** | DNS | Global | Failover DNS multi-region |

Regle apps web multi-region: **Front Door + WAF**. Apps mono-region intra-VNet: App Gateway.

## 5. DNS prive et Private Endpoints

Quand tu crees un Private Endpoint pour `mysql.database.windows.net`, il faut resoudre en IP privee. Il faut un **Private DNS Zone** lie au VNet.

Table des zones DNS par service:

| Service | Zone DNS privee |
|---|---|
| Azure SQL | `privatelink.database.windows.net` |
| Key Vault | `privatelink.vaultcore.azure.net` |
| Storage Blob | `privatelink.blob.core.windows.net` |
| Service Bus | `privatelink.servicebus.windows.net` |
| ACR | `privatelink.azurecr.io` |
| Cosmos SQL | `privatelink.documents.azure.com` |

En Hub-Spoke: **une seule Private DNS Zone par service, dans le hub**, liee a tous les spokes.

## 6. Terraform (VNet + subnet + NSG + PE)

```hcl
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-prod"
  address_space       = ["10.1.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

resource "azurerm_subnet" "app" {
  name                 = "snet-app"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.1.1.0/24"]
  delegation {
    name = "app-service"
    service_delegation {
      name    = "Microsoft.Web/serverFarms"
      actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
    }
  }
}

resource "azurerm_subnet" "data" {
  name                 = "snet-data"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.1.2.0/24"]
  private_endpoint_network_policies = "Disabled"
}

resource "azurerm_network_security_group" "app" {
  name                = "nsg-app"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_private_endpoint" "sql" {
  name                = "pe-sql-prod"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  subnet_id           = azurerm_subnet.data.id

  private_service_connection {
    name                           = "psc-sql"
    private_connection_resource_id = azurerm_mssql_server.sql.id
    subresource_names              = ["sqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.sql.id]
  }
}
```

## 7. Azure Firewall + UDR (force le trafic egress via le hub)

```hcl
resource "azurerm_route_table" "spoke_egress" {
  name                = "rt-spoke-egress"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

resource "azurerm_route" "default_via_fw" {
  name                   = "default-via-fw"
  resource_group_name    = azurerm_resource_group.rg.name
  route_table_name       = azurerm_route_table.spoke_egress.name
  address_prefix         = "0.0.0.0/0"
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = var.firewall_private_ip
}
```

## 8. Bastion (SSH/RDP sans IP publique sur les VMs)

```text
Dev browser -> Azure Portal -> Bastion (public IP) -> VM (private IP only)
```
La VM n'a pas d'IP publique. Bastion authentifie via Entra ID.

## 9. Cas d'usage reels
1. **API .NET publique + backend prive**: Front Door -> App Service (VNet integration) -> Private Endpoint SQL/KV/Storage.
2. **Hybrid**: VPN Gateway ou ExpressRoute pour relier on-prem au hub.
3. **AKS prive**: cluster + node pool sans IP publique, egress via Firewall.
4. **Multi-region actif/actif**: Front Door + 2 App Services + 2 SQL avec auto-failover group.

## 10. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| App Service ne joint pas SQL prive | VNet integration manquante | Subnet dedie /27 + integration |
| DNS resout en IP publique | Private DNS Zone pas liee au VNet | Lier zone au VNet |
| NSG bloque tout | Rule DENY inbound trop stricte | Whitelist explicite + rules AllowAzureLoadBalancer |
| Cost egress explosion | Traffic inter-region non tarifie | Design region-locale |
| PE cree mais inaccessible | `Approval pending` | `az network private-endpoint-connection approve` |
| UDR piege le trafic Azure services | Force route via Firewall pour Azure PaaS | Utiliser `AzureCloud` service tag |

## 11. Bonnes pratiques
- **Hub and Spoke** des le depart.
- Private Endpoints partout, **`public network access disabled`** sur les PaaS.
- **Une Private DNS Zone par service, dans le hub**.
- CIDR planifie avant, jamais retro-fitte.
- NSG stateful + rules explicites.
- Bastion + JIT VM access pour toute VM.
- Front Door + WAF pour l'internet-facing.
- Diagnostics on VNet Flow Logs -> Log Analytics.

## 12. Exercices
1. Deploie un hub avec Firewall + Bastion et 2 spokes (prod, dev) peers.
2. Depuis le spoke prod, deploie App Service + SQL + KV avec Private Endpoints.
3. Verifie: `nslookup sql-app.database.windows.net` depuis une VM du spoke -> IP privee.
4. Force le trafic egress a passer par le Firewall via UDR. Verifie les logs Firewall.
5. Bonus: ajoute Front Door + WAF devant l'App Service.








