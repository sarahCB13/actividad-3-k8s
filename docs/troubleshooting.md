# Solución de problemas

## ImagePullBackOff

1. Consulta kubectl --context kind-micro-gitops -n micro-dev describe pod NOMBRE y revisa Events.
2. Compara la imagen del pod con el resumen de Actions. El nombre debe estar en minúsculas y el SHA debe existir en GHCR.
3. Verifica la visibilidad pública del paquete y que la imagen sea para la arquitectura del nodo. Para una comprobación anónima, usa docker pull con una configuración temporal sin credenciales.
4. Si aparece 0.1.0 en un pod, revisa el commit del bot o ejecuta la primera promoción antes del Sync de prod.

## Bucle de CI o ausencia de ejecución

Los commits del bot modifican los overrides y contienen [skip ci]. Los disparadores ignoran cambios exclusivos en helm/micro/values-*.yaml, archivos Markdown y docs/. Un push hecho con GITHUB_TOKEN tampoco dispara de nuevo el evento push de Actions. Para demostrar una compilación nueva, incluye un cambio de código o del chart base. Si solo cambia APP_MESSAGE en el override, observa en Argo CD el rollout por checksum.

## 403 publicando o empujando el commit

- Para 403 en GHCR, revisa packages: write del job y el acceso del repositorio al paquete. Un paquete preexistente puede requerir que lo vincules al repositorio en **Package settings → Manage Actions access**.
- Para 403 en git push, revisa contents: write, las reglas de main y las políticas de Actions de la organización. Usa un repositorio académico donde el token del workflow pueda escribir en main.
- Si git rechaza un push por avance simultáneo de main, comprueba el commit más reciente y el resumen. La nueva ejecución de código debe registrar su propio tag.

## Argo CD OutOfSync o Unknown

```bash
kubectl --context kind-micro-gitops -n argocd get applications
kubectl --context kind-micro-gitops -n argocd describe application micro-dev
kubectl --context kind-micro-gitops -n argocd logs deploy/argocd-repo-server --tail=60
```

- **Unknown**. Comprueba que main existe y que repoURL en la Application y sourceRepos en el AppProject coinciden. Verifica que GitHub sea accesible desde el clúster y que el chart esté en helm/micro.
- **OutOfSync en dev**. Revisa las condiciones de la Application, el intervalo de reconciliación y los eventos del Deployment. **Refresh** pide comparar Git y el clúster.
- **OutOfSync en prod**. Tras promover, la diferencia es esperada hasta que el operador seleccione **Sync**.
- **Progressing o Degraded**. Comprueba eventos, probes y logs del pod. Un problema de imagen o falta de recursos puede impedir que el Deployment llegue a Healthy.

## Demoras de sincronización

Confirma primero que llegó el commit del bot a main. Argo CD consulta Git periódicamente. Para una demo local puedes activar el intervalo de 30 segundos en el script 02. Cuando el pod cambie, el script 04 restablece su port-forward.

## Puerto ocupado

Usa DEMO_PORT=8001 bash scripts/04-demo.sh para dev. Para Argo CD, cambia el extremo local a 8081:443 y navega a https://localhost:8081. Un port-forward de kubectl a un Service sigue conectado a un pod concreto y termina si ese pod desaparece.

## kind se detiene al iniciar el plano de control

Ejecuta el script 01 para que kind use la configuración del proyecto. Ese archivo habilita compatibilidad con motores locales que aún usan cgroup v1. Si kubeadm informa que no puede conectarse a la API, comprueba el modo de Docker y revisa los logs del nodo con kind export logs. [Transición a cgroup v2](https://kubernetes.io/blog/2026/10/06/kubernetes-cgroups-v2-shift/)

## HPA sin métricas

Mira los eventos del HPA con `kubectl --context kind-micro-gitops -n micro-prod describe hpa micro-prod`. Si la CPU aparece como `unknown`, comprueba la API de métricas. El HPA mantiene un mínimo configurado de tres réplicas. En minikube se puede activar con `minikube addons enable metrics-server`. [Instalación de Metrics Server](https://github.com/kubernetes-sigs/metrics-server#installation)

Si vas a demostrar métricas en el kind local del ejercicio, instala Metrics Server en el clúster y permite que consulte los kubelets de kind con certificados autofirmados. Ejecuta la instalación una vez y espera a que se recopilen las primeras métricas.

```bash
kubectl --context kind-micro-gitops apply \
  -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.1/components.yaml
kubectl --context kind-micro-gitops -n kube-system patch deployment metrics-server \
  --type=json -p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
kubectl --context kind-micro-gitops -n kube-system rollout status deployment/metrics-server
kubectl --context kind-micro-gitops wait --for=condition=Available \
  apiservice/v1beta1.metrics.k8s.io --timeout=90s
kubectl --context kind-micro-gitops top pods -n micro-prod
```
