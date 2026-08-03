# AKS (Azure Kubernetes Service)

## Ce que tu vas apprendre
- Anatomie AKS: **control plane manage**, **node pools**, **system vs user pools**.
- Deployer une **API .NET** en pod: Dockerfile, manifest, Ingress, HPA.
- **Workload Identity** (federation OIDC): un pod obtient un token Entra ID sans secret.
- **AGIC** / **Application Gateway Ingress**, **App Routing** (nginx managed).
- Autoscaling: **HPA**, **KEDA**, **Cluster Autoscaler**, **Node Auto Provisioning**.
- Securite: private cluster, image scanning (Defender), Network Policies.

## 1. Vue d'ensemble

```text
+------------------- AKS control plane (manage) ------------------+
|  API server (kubectl), etcd, scheduler                          |
+-----------------------------------------------------------------+
                             |
             +---------------+---------------+
             v                               v
+------- System node pool -------+   +----- User node pool(s) ----+
|  Standard_D4s_v5, taints CriticalAddonsOnly | | apps, spot, gpu |
|  CoreDNS, konnectivity, coredns, kube-proxy | |                 |
+-------------------------------+   +----------------------------+
             |
             v (pods)
+---- Ingress (AGIC / App Routing nginx) ----+
|  routes HTTP -> Services -> Pods            |
+---------------------------------------------+
```

Control plane = **gratuit** (SKU Free) ou payant (SKU Standard avec SLA 99.95%).

## 2. Node pools

| Pool | Role |
|---|---|
| **System** | CoreDNS, konnectivity, addons AKS. Taint `CriticalAddonsOnly=true:NoSchedule` |
| **User** | Tes apps. Peut etre `Regular` (paye plein), `Spot` (~80% moins cher mais evictable) |
| **GPU** | VMs Nsv2/Ncsv3 pour ML |
| **Windows** | Containers Windows |

Bonnes pratiques:
- Au moins **1 system + 1 user pool**.
- Zones activees (`zones = [1, 2, 3]`) en region multi-AZ.
- Multiple pools user pour isoler par workload / SKU.

## 3. Networking

| Plugin | Cas |
|---|---|
| **kubenet** (legacy) | Pods NAT-e derriere l'IP node | Simple, limite |
| **Azure CNI** | Pods dans le VNet, IP subnet | Standard entreprise |
| **Azure CNI Overlay** | Pods dans un overlay, moins d'IPs consommees | **Recommande** en 2026 |
| **Cilium (Azure CNI powered by Cilium)** | eBPF, Network Policies performantes | **Recommande** modernes |

Modes:
- **Public cluster**: API server public.
- **Private cluster** (`api-server-authorized-ip-ranges` ou fully private link): API server accessible seulement via VNet -> obligatoire prod entreprise.

## 4. Une API .NET dans AKS

### 4.1 Dockerfile minimal
```dockerfile
FROM mcr.microsoft.com/dotnet/sdk:9.0 AS build
WORKDIR /src
COPY *.csproj .
RUN dotnet restore
COPY . .
RUN dotnet publish -c Release -o /app --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:9.0
WORKDIR /app
COPY --from=build /app .
USER app
ENTRYPOINT ["dotnet", "OrdersApi.dll"]
```

### 4.2 Build + push vers ACR
```bash
az acr build -r acrprod -t api-orders:v1.0.0 .
```

### 4.3 Manifests kustomize

`deployment.yaml`:
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-orders
  labels: { app: api-orders }
spec:
  replicas: 3
  selector: { matchLabels: { app: api-orders } }
  template:
    metadata:
      labels: { app: api-orders, azure.workload.identity/use: "true" }
    spec:
      serviceAccountName: sa-orders
      containers:
        - name: api
          image: acrprod.azurecr.io/api-orders:v1.0.0
          ports: [{ containerPort: 8080 }]
          env:
            - { name: ASPNETCORE_URLS, value: "http://+:8080" }
            - { name: KEYVAULT_URI,   value: "https://kv-prod.vault.azure.net/" }
          readinessProbe:
            httpGet: { path: /health/ready, port: 8080 }
            periodSeconds: 5
          livenessProbe:
            httpGet: { path: /health/live, port: 8080 }
            periodSeconds: 10
          resources:
            requests: { cpu: "100m", memory: "256Mi" }
            limits:   { cpu: "1",    memory: "512Mi" }
---
apiVersion: v1
kind: Service
metadata: { name: api-orders }
spec:
  selector: { app: api-orders }
  ports: [{ port: 80, targetPort: 8080 }]
```

### 4.4 Ingress (App Routing nginx managed)
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: api-orders
  annotations:
    kubernetes.io/ingress.class: webapprouting.kubernetes.azure.com
spec:
  rules:
    - host: api.contoso.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend: { service: { name: api-orders, port: { number: 80 } } }
```

## 5. Workload Identity (le pattern **Managed Identity dans un pod**)

Sans Workload Identity, un pod doit charger une connection string. Avec, il obtient un **token Entra ID** via une User-Assigned MI, federee au ServiceAccount K8s.

```text
Pod -> ServiceAccount (annotate client-id) -> OIDC issuer AKS -> Entra ID
Entra ID emet un token pour la User-Assigned MI federee au SA
Le pod utilise DefaultAzureCredential et parle a KV/SQL/Storage
```

Etapes:
1. Activer OIDC + Workload Identity sur AKS (`--enable-oidc-issuer --enable-workload-identity`).
2. Creer une User-Assigned MI + role sur la ressource cible (ex: `Key Vault Secrets User`).
3. Creer un **federated credential**: `subject=system:serviceaccount:default:sa-orders`, `issuer=<AKS OIDC URL>`.
4. Annoter le ServiceAccount:
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: sa-orders
  annotations:
    azure.workload.identity/client-id: "<mi-client-id>"
```
5. Ton code C# reste: `new DefaultAzureCredential()`.

Terraform (extrait):
```hcl
resource "azurerm_kubernetes_cluster" "aks" {
  name                = "aks-prod"
  # ...
  oidc_issuer_enabled       = true
  workload_identity_enabled = true
  network_profile { network_plugin = "azure"; network_plugin_mode = "overlay"; network_policy = "cilium" }
  private_cluster_enabled   = true
}

resource "azurerm_federated_identity_credential" "fed" {
  name                = "fed-sa-orders"
  resource_group_name = azurerm_resource_group.rg.name
  parent_id           = azurerm_user_assigned_identity.orders.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  subject             = "system:serviceaccount:default:sa-orders"
}
```

## 6. Autoscaling

| Type | Sur quoi | Cas |
|---|---|---|
| **HPA** (Horizontal Pod Autoscaler) | CPU/memoire/custom metrics | Scale pods |
| **KEDA** | Event-driven (SB queue length, Kafka lag) | Scale sur file d'attente |
| **Cluster Autoscaler** | Pods pending | Scale nodes |
| **Node Auto Provisioning (NAP)** | Karpenter-like | Cree pool optimal auto |

HPA exemple:
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata: { name: api-orders }
spec:
  scaleTargetRef: { apiVersion: apps/v1, kind: Deployment, name: api-orders }
  minReplicas: 3
  maxReplicas: 20
  metrics:
    - type: Resource
      resource: { name: cpu, target: { type: Utilization, averageUtilization: 60 } }
```

KEDA sur Service Bus:
```yaml
apiVersion: keda.sh/v1alpha1
kind: ScaledObject
metadata: { name: worker-orders }
spec:
  scaleTargetRef: { name: worker-orders }
  minReplicaCount: 0
  maxReplicaCount: 30
  triggers:
    - type: azure-servicebus
      metadata:
        namespace: sb-prod
        queueName: orders
        messageCount: "5"
      authenticationRef: { name: keda-wi }  # workload identity
```

## 7. Securite
- **Private cluster** + private endpoint.
- **Network Policies** (Cilium) pour isoler namespaces.
- **Pod Security Standards** `restricted` sur les namespaces apps.
- **Image scanning**: Defender for Containers (ACR + runtime).
- **Secrets Store CSI Driver + KV**: monte des secrets KV comme volumes.
- **NON-root user** dans les Dockerfiles.
- **Azure RBAC for Kubernetes**: RBAC K8s pilote par Entra ID.

## 8. Cas d'usage reels
1. **API .NET** + Ingress App Routing + Workload Identity vers KV/SQL.
2. **Worker** consommateur Service Bus, KEDA scale to zero.
3. **Multi-tenant SaaS** avec namespaces par tenant + Network Policies.
4. **GitOps** avec Flux/Argo pour prod.

## 9. Erreurs frequentes
| Erreur | Cause | Fix |
|---|---|---|
| `ImagePullBackOff` | ACR + AKS pas linkes | `az aks update --attach-acr` OU role `AcrPull` sur MI kubelet |
| Pod OOMKilled | Limit trop bas | Augmenter limit + verifier heap dotnet |
| HPA ne scale pas | Metrics server / requests manquants | Definir `resources.requests` |
| Workload Identity KO | Annotation manquante sur SA + label pod | Verifier `azure.workload.identity/*` |
| Cluster autoscaler bloque | No available quotas region | Verifier quotas VM SKU |
| `403` KV depuis pod | Federated credential subject faux | Verifier `namespace:sa` |
| Cost qui explose | System pool trop gros + no spot | Passer user pool en Spot + right-sizing |

## 10. Bonnes pratiques
- **Private cluster** + Azure CNI Overlay + Cilium.
- Workload Identity **partout** (jamais de secret dans un pod).
- Requests/limits **obligatoires**.
- Readiness + Liveness probes.
- Node auto-upgrade + cluster auto-upgrade en pre-prod.
- Namespaces par app + Network Policies.
- GitOps (Flux/Argo).
- Backup etcd via Azure Backup pour AKS.
- Alerting sur `Pod not ready`, `Node not ready`, `PVC pending`.

## 11. Exercices
1. Cree un cluster AKS prive, avec Cilium, OIDC + workload identity.
2. Deploie une API .NET (Dockerfile + Deployment + Service + Ingress App Routing).
3. Ajoute Workload Identity: le pod lit un secret Key Vault via `DefaultAzureCredential`.
4. Ajoute HPA CPU + KEDA sur une queue SB pour un worker.
5. Bonus: mets un Front Door devant, Network Policies restrictives, image scanning Defender.








