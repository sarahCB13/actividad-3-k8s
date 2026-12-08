# Trabajo K8S | Microservicio de tareas con GitOps

API de tareas en memoria, empaquetada como imagen Docker y desplegada en Kubernetes con Helm y Argo CD. El objetivo es seguir una versión desde el commit de código hasta el pod que responde en `/version`. Dev se actualiza automáticamente. Prod requiere una promoción y una sincronización manual.

## Arquitectura

```mermaid
flowchart LR
  Dev["Desarrolladora"] -->|"git push a main"| Git["GitHub · repositorio"]
  Git -->|"evento push"| CI["GitHub Actions · pruebas y compilación"]
  CI -->|"publica imagen sha-..."| GHCR["GHCR · imagen pública"]
  CI -->|"registra el tag de dev"| Git
  subgraph K["Kubernetes local · kind"]
    Argo["Argo CD"]
    D["micro-dev · sincronización automática"]
    P["micro-prod · sincronización manual"]
    Argo -->|"renderiza Helm y reconcilia"| D
    Argo -->|"renderiza Helm al aprobar Sync"| P
  end
  Argo -->|"consulta Git"| Git
  D -->|"descarga imagen"| GHCR
  P -->|"descarga imagen"| GHCR
```

GitHub Actions ejecuta pruebas, publica la imagen y actualiza Git. Argo CD consulta el repositorio y aplica los manifiestos del chart desde el clúster. Este flujo pull permite trabajar con un clúster local sin exponerlo a internet ni entregar credenciales de Kubernetes a CI. Los comandos `kubectl apply`, `helm install` y `helm upgrade` quedan fuera del pipeline. Git conserva la auditoría y permite revertir el tag con `git revert`. [Arquitectura](docs/arquitectura.md) · [Decisiones](docs/decisiones.md)

## Herramientas y versiones

| Componente | Versión de referencia |
| --- | --- |
| Python e imagen base | 3.12 y python:3.12-slim |
| FastAPI, Pydantic, Uvicorn | 0.165.2, 2.14.4, 0.56.0 |
| pytest, HTTPX, Ruff | 9.2.0, 0.29.0, 0.17.6 |
| Docker Engine | 29.10.1 en la verificación local |
| kind y Kubernetes | kind 0.33.0, Kubernetes 1.37.0 |
| kubectl | 1.36.1 o una versión compatible con el servidor |
| Helm, Argo CD | 4.3.3, 3.6.4 |
| GitHub Actions | checkout v7, setup-python v7, Buildx v4, login v4, metadata v6, build-push v7 |
| yq | 4.54.3, descargado por los jobs que editan valores |
| GHCR | Registro de contenedores administrado por GitHub |

## Estructura

```text
.
├── app/                    API, modelos y configuración por entorno
├── tests/                  Pruebas de HTTP, configuración y logging
├── requirements*.txt       Dependencias de ejecución y desarrollo
├── pyproject.toml          Configuración de Ruff y pytest
├── Dockerfile              Etapas de compilación y ejecución
├── .dockerignore           Contexto de compilación
├── helm/micro/             Chart, valores por entorno y plantillas
├── argocd/                 AppProject y Applications de dev y prod
├── kind/                   Configuración del clúster local
├── .github/workflows/      CI/CD de dev y promoción de prod
├── scripts/                Creación, instalación, bootstrap, demo y limpieza
├── docs/                   Arquitectura, ADR y solución de problemas
├── Makefile                Atajos opcionales
├── .gitattributes          Finales LF para Bash, Makefile y Dockerfile
└── .gitignore              Exclusiones locales
```

## Arranque desde cero

### 1. Validar el entorno

Instala Git, Python 3.12, Docker con contenedores Linux, kind, kubectl, Helm y curl. Los comandos se ejecutan desde la raíz del proyecto con Bash. En Windows usa Git Bash y comprueba que los ejecutables estén en su PATH. GNU Make es opcional. El pipeline publica para linux/amd64. Usa un clúster de la misma arquitectura para la demostración.

```bash
python --version
docker info
kind version
kubectl version --client
helm version
```

Prueba la API en local. En Git Bash de Windows sustituye la ruta de activación por .venv/Scripts/activate. Si python apunta a otra versión, invoca el ejecutable de Python 3.12 explícitamente al crear el entorno.

```bash
python -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m ruff check .
python -m pytest -q
python -m app.main
```

En otra terminal consulta http://127.0.0.1:8000/health. Detén el servidor antes de usar el puerto 8000 para Docker o la demo. Con Make, make lint test y make run ejecutan las mismas comprobaciones. Para probar Docker usa make docker-build y make docker-run, o ejecuta los comandos siguientes.

```bash
docker build -t micro-tareas:0.1.0 --build-arg APP_VERSION=0.1.0 .
docker run --rm -p 127.0.0.1:8000:8000 micro-tareas:0.1.0
```

### 2. Publicar el repositorio y la primera imagen

1. Crea un repositorio público vacío en GitHub. En Settings → Actions → General → Workflow permissions selecciona **Read and write permissions** si la política de tu organización lo permite. Verifica que las reglas de main permitan al token del workflow actualizar esa rama en el repositorio de la práctica. Los permisos concretos se declaran por job. [Permisos de GitHub Actions](https://docs.github.com/en/actions/how-tos/security-for-github-actions/security-guides/automatic-token-authentication)
2. Este proyecto está configurado para `sarahCB13/actividad-3-k8s`. Si publicas una copia, actualiza `image.repository` en `helm/micro/values.yaml` a `ghcr.io/usuario/repositorio`, en minúsculas. Edita la URL en los tres manifiestos de `argocd/` o exporta `GITOPS_REPO_URL` con la URL HTTPS de tu copia al ejecutar el script 03.
3. Desde la raíz ejecuta lo siguiente, sustituyendo USUARIO y REPOSITORIO. Si ya tienes el repositorio clonado y el remoto configurado, agrega estos archivos y haz commit y push a main.

```bash
git init -b main
git remote add origin https://github.com/USUARIO/REPOSITORIO.git
git add .
git commit -m "feat: implementar microservicio de tareas con GitOps"
git push -u origin main
```

4. En **Actions** espera que termine **CI/CD de tareas**. Comprueba que el bot creó un commit chore(deploy) con el nuevo tag y actualiza tu copia con git pull --ff-only.
5. En el perfil u organización abre **Packages → paquete del repo → Package settings → Change visibility → Public**. La visibilidad del repositorio y la del paquete se configuran por separado. Verifica que la imagen pueda descargarse sin iniciar sesión, usando la referencia del resumen. El tag inicial 0.1.0 sirve para el chart y para Docker local. En GHCR el workflow publica tags por SHA. [Visibilidad de paquetes](https://docs.github.com/en/packages/learn-github-packages/configuring-a-packages-access-control-and-visibility)

### 3. Instalar kind y Argo CD

```bash
bash scripts/01-create-cluster.sh
bash scripts/02-install-argocd.sh
bash scripts/03-bootstrap-apps.sh
kubectl --context kind-micro-gitops -n argocd port-forward svc/argocd-server 8080:443
```

Abre https://localhost:8080, acepta el certificado local e inicia sesión como admin con la contraseña inicial mostrada por el instalador. En la UI verifica que micro-dev llegue a **Synced** y **Healthy**. micro-prod espera tu primera promoción y Sync. El instalador incluye líneas comentadas para reducir la espera de reconciliación en las pruebas locales.

Alternativa con minikube. Ejecuta minikube start --driver=docker, exporta KUBE_CONTEXT=minikube, continúa desde el script 02 y usa --context minikube en los comandos de kubectl. Para eliminar esa alternativa usa minikube delete al terminar.

### 4. Consultar la versión desplegada

```bash
bash scripts/04-demo.sh
```

El script abre un túnel local al Service de dev y consulta /version cada dos segundos. Si Kubernetes reemplaza el pod, el script vuelve a conectar. Usa otra terminal para git push o para seguir el rollout.

```bash
kubectl --context kind-micro-gitops -n micro-dev get pods -w
kubectl --context kind-micro-gitops -n micro-dev rollout status deploy/micro-dev
```

## Pipeline

| Job | Qué hace |
| --- | --- |
| test | Python 3.12 con caché de pip, Ruff y pytest |
| helm-lint | Lint y render de Helm con defaults, dev y prod |
| build-push | Construye y publica ghcr.io/usuario/repositorio:sha-xxxxxxx. El mismo tag se pasa a APP_VERSION y la revisión completa queda en el label OCI |
| update-manifest | Comprueba que la publicación todavía corresponde a main, actualiza image.tag de dev con yq, registra un commit del bot y publica el resumen |

Los pull requests a main ejecutan las dos primeras comprobaciones y no publican. En push a main, los dos últimos jobs solo avanzan si pasan las validaciones. La concurrencia cancela ejecuciones anteriores de la misma rama y el job de Git hace pull --rebase antes del push. Los cambios limitados a overrides, Markdown o docs quedan fuera de CI. El marcador [skip ci] y el comportamiento de GITHUB_TOKEN añaden otras barreras contra un bucle. Un cambio exclusivo del ConfigMap vía valores sigue llegando a Argo CD a través de Git. [Disparadores de GitHub Actions](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow)

## Valores de Helm y promoción

Helm parte de helm/micro/values.yaml y superpone el archivo definido en la Application. El Deployment usa un checksum del ConfigMap para crear pods cuando cambian sus variables. APP_VERSION coincide con la etiqueta del contenedor.

| Ajuste | Defaults | Dev | Prod |
| --- | --- | --- | --- |
| Namespace de Argo CD | Según la release | micro-dev | micro-prod |
| Réplicas | 1 fija | 1 fija | 3–6, con HPA |
| CPU request / limit | 50m / 250m | 25m / 150m | 100m / 500m |
| Memoria request / limit | 64Mi / 128Mi | 48Mi / 96Mi | 96Mi / 192Mi |
| APP_ENV / LOG_LEVEL | local / info | dev / debug | prod / info |
| image.tag | appVersion 0.1.0 | SHA publicado por CI | SHA promovido manualmente |
| Service | ClusterIP en 8000 | Heredado | Heredado |

Prod usa métricas de CPU con objetivo del 70 %. Para medir uso y escalar a partir de ese objetivo, el clúster necesita Metrics Server. El chart crea el HPA y conserva su mínimo de tres réplicas. Consulta [HPA sin métricas](docs/troubleshooting.md#hpa-sin-métricas) si quieres mostrar el autoscaling.

1. Confirma la versión en /version de dev. En GitHub abre **Actions → Promover dev a prod → Run workflow**, selecciona main y ejecútalo.
2. Comprueba el commit chore(deploy) de prod. Luego abre micro-prod en Argo CD, revisa el diff y selecciona **Sync → Synchronize**.
3. Espera **Synced / Healthy** y comprueba el SHA y el entorno mediante /version de prod.

```bash
kubectl --context kind-micro-gitops -n micro-prod get deploy,pods,hpa
kubectl --context kind-micro-gitops -n micro-prod port-forward svc/micro-prod 8002:8000
# En otra terminal
curl -fsS http://127.0.0.1:8002/version
```

## Probar endpoints

Con el servidor local, Docker o el port-forward de dev activos. La API devuelve HTTP 201 al crear, 204 al borrar, 404 para un UUID válido ausente y 422 para datos inválidos.

```bash
BASE=http://127.0.0.1:8000
curl -fsS "$BASE/health"
curl -fsS "$BASE/ready"
curl -fsS "$BASE/version"
curl -fsS "$BASE/tasks"
curl -i -X POST "$BASE/tasks" -H 'Content-Type: application/json' \
  -d '{"title":"Verificar despliegue"}'

# Sustituye UUID_DEVUELTO por el id de la respuesta anterior.
TASK_ID=UUID_DEVUELTO
curl -i "$BASE/tasks/$TASK_ID"
curl -i -X DELETE "$BASE/tasks/$TASK_ID"
curl -i "$BASE/tasks/$TASK_ID"
```

FastAPI ofrece Swagger UI en /docs. Las tareas viven en memoria de cada pod y se pierden cuando se reemplaza. Con varias réplicas, un GET puede llegar a un pod distinto del que recibió el POST. Usa dev para demostrar el CRUD y /version para identificar pods en ambos entornos.

La configuración se lee al inicio desde `APP_NAME`, `APP_ENV`, `APP_VERSION`, `APP_MESSAGE`, `LOG_LEVEL` y `PORT`. La aplicación y Uvicorn escriben logs JSON a stdout. Usa `debug` para registrar también la creación y eliminación de tareas.

## Rúbrica y evidencias

| Criterio | Evidencia del repositorio | Comprobación |
| --- | --- | --- |
| Microservicio, Docker, Helm, Kubernetes y Argo CD | app/, tests/, Dockerfile, helm/micro/, argocd/ | Swagger o curl, dev Synced / Healthy, versión y hostname del pod |
| Pipeline y automatización | [CI/CD](.github/workflows/ci-cd.yaml), [promoción](.github/workflows/promote-prod.yaml) | Push, jobs en verde, paquete público, commit del bot y nuevo SHA en /version |
| Documentación y código | README, [arquitectura](docs/arquitectura.md), [ADR](docs/decisiones.md) y [solución de problemas](docs/troubleshooting.md) | Pasos reproducibles de instalación, promoción y rollback |

El monorepo mantiene juntas la aplicación y la definición de despliegue. Para producción, separar el repositorio de código del repositorio GitOps facilitaría el control de acceso y las promociones. Mejoras futuras para evaluar incluyen Argo CD Image Updater, análisis con Trivy y SBOM, Ingress con TLS, Sealed Secrets y entrega progresiva con Argo Rollouts.

Para eliminar el clúster local de la actividad cuando termines, ejecuta bash scripts/99-cleanup.sh.
