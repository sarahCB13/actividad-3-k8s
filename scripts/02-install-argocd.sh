#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require_commands kubectl
argo_version=v3.6.4

kube create namespace argocd --dry-run=client -o yaml | kube apply -f -
kube -n argocd apply --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/$argo_version/manifests/install.yaml"

# Para reducir la espera durante las pruebas locales, descomenta estas líneas.
# El jitter se deja en cero para que el nuevo intervalo sea predecible.
# kube -n argocd patch configmap argocd-cm --type merge \
#   -p '{"data":{"timeout.reconciliation":"30s","timeout.reconciliation.jitter":"0s"}}'
# kube -n argocd rollout restart deployment/argocd-repo-server statefulset/argocd-application-controller

kube -n argocd rollout status deployment --timeout=300s
kube -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

# El secreto inicial puede haberse eliminado tras cambiar la contraseña.
if password="$(kube -n argocd get secret argocd-initial-admin-secret \
    --ignore-not-found -o go-template='{{.data.password | base64decode}}')" && [[ -n "$password" ]]; then
  printf 'Usuario inicial: admin\nContraseña inicial: %s\n' "$password"
else
  printf 'Usa la contraseña de admin ya configurada. Si es la primera instalación, consulta el secreto argocd-initial-admin-secret cuando aparezca.\n'
fi

printf 'Interfaz: https://localhost:8080\n'
printf 'kubectl --context %q -n argocd port-forward svc/argocd-server 8080:443\n' "$(kube_context)"
