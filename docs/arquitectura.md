# Arquitectura y flujo de despliegue

La API de tareas es un microservicio desplegable en un contenedor. Cada proceso conserva sus tareas en memoria y transcribe su configuración del entorno al iniciar. El puerto HTTP de Kubernetes se publica dentro del clúster con un Service de tipo ClusterIP. Para la práctica se abre un túnel local temporal al Service.

## Componentes

```mermaid
flowchart TB
  subgraph GH["GitHub"]
    Branch["main · código y estado deseado"]
    Actions["GitHub Actions"]
    Package["GHCR · imagen pública"]
    Branch -->|"push o pull request"| Actions
    Actions -->|"imagen por SHA"| Package
    Actions -->|"commit de values-dev.yaml"| Branch
  end
  subgraph Cluster["kind · Kubernetes"]
    subgraph Control["namespace argocd"]
      Controller["Argo CD · AppProject micro"]
    end
    subgraph Development["namespace micro-dev"]
      DevCM["ConfigMap dev"]
      DevS["Service dev"]
      DevPods["Deployment · 1 pod inicial"]
      DevCM -->|"variables de entorno"| DevPods
      DevS -->|"tráfico hacia pods listos"| DevPods
    end
    subgraph Production["namespace micro-prod"]
      ProdCM["ConfigMap prod"]
      ProdS["Service prod"]
      ProdPods["Deployment · 3 a 6 pods"]
      HPA["HPA · CPU al 70 %"]
      ProdCM -->|"variables de entorno"| ProdPods
      ProdS --> ProdPods
      HPA -->|"ajusta escala según métricas"| ProdPods
    end
    Controller -->|"render Helm y sync automático"| DevPods
    Controller -->|"render Helm y sync manual"| ProdPods
  end
  Controller -->|"consulta revisión y valores"| Branch
  DevPods -->|"Kubelet descarga imagen"| Package
  ProdPods -->|"Kubelet descarga imagen"| Package
```

El AppProject permite exclusivamente el repositorio del ejercicio y los destinos micro-dev y micro-prod. Argo CD usa Helm para renderizar el chart. Kubernetes crea los contenedores, evalúa readiness y liveness y mantiene las réplicas declaradas. Con HPA activo, el controlador de autoscaling gestiona las réplicas de prod.

## Secuencia de un despliegue en dev

```mermaid
sequenceDiagram
  actor D as Desarrolladora
  participant G as GitHub main
  participant A as GitHub Actions
  participant R as GHCR
  participant C as Argo CD
  participant K as Kubernetes
  D->>G: git push con cambio de código
  G->>A: evento push
  A->>A: Ruff, pytest, Helm lint y template
  A->>R: publicar imagen sha-xxxxxxx
  A->>G: commit de values-dev.yaml con el tag
  C->>G: consultar main
  G-->>C: nueva revisión de GitOps
  C->>C: renderizar chart y valores de dev
  C->>K: reconciliar manifiestos
  K->>R: descargar imagen por tag
  K->>K: reemplazar pods y verificar sondas
  D->>K: consultar /version por port-forward
  K-->>D: nuevo SHA y hostname del pod
```

Argo CD muestra como revisión el SHA del commit que contiene el estado deseado. /version muestra el tag de la imagen, basado en el SHA del commit de código. Ambos hashes cumplen funciones distintas y normalmente tienen valores distintos. El checksum del ConfigMap también cambia la plantilla del pod al actualizar sus variables.

## Pull y push

| Aspecto | Pull usado en el proyecto | Push desde CI |
| --- | --- | --- |
| Quién aplica manifiestos | Argo CD, desde el clúster | El runner, mediante acceso a Kubernetes |
| Conectividad | Salida desde el clúster a GitHub y al registro | El runner debe alcanzar la API de Kubernetes |
| Credenciales | El token de Actions escribe en Git y GHCR | CI necesita credenciales para desplegar en cada destino |
| Auditoría | Historial Git del estado deseado y registros de Argo CD | Registros del runner y de Kubernetes |
| Recuperación | Revertir un commit en Git y dejar que Argo CD reconcilie dev | Ejecutar desde CI otro despliegue con la versión anterior |

La promoción registra en Git el SHA validado en dev y requiere Sync en prod. Conserva las versiones de GHCR que quieras poder restaurar. Para revertir dev, git revert del commit del bot restaura el tag anterior. Argo CD lo aplica cuando detecta ese cambio, siempre que la imagen anterior siga disponible.
