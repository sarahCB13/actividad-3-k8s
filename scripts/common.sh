#!/usr/bin/env bash
set -euo pipefail

require_commands() {
  local tool
  for tool in "$@"; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      printf 'Falta el comando %s en el PATH.\n' "$tool" >&2
      exit 1
    fi
  done
}

cluster_name() {
  printf '%s\n' "${KIND_CLUSTER_NAME:-micro-gitops}"
}

kube_context() {
  printf '%s\n' "${KUBE_CONTEXT:-kind-$(cluster_name)}"
}

kube() {
  # Fijar el contexto evita que un cambio del contexto activo afecte otro clúster.
  kubectl --context "$(kube_context)" "$@"
}
