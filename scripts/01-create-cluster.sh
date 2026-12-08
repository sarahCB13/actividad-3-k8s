#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require_commands kind kubectl helm docker
if ! docker info >/dev/null 2>&1; then
  printf 'Inicia Docker con el motor de contenedores Linux y vuelve a intentar.\n' >&2
  exit 1
fi

root="$(cd "$(dirname "$0")/.." && pwd)"
name="$(cluster_name)"
clusters="$(kind get clusters)"
if grep -Fxq "$name" <<< "$clusters"; then
  printf 'El clúster %s existe. Validando su nodo.\n' "$name"
else
  kind create cluster --name "$name" --config "$root/kind/kind-config.yaml" --wait 180s
fi

kubectl --context "kind-$name" wait --for=condition=Ready nodes --all --timeout=180s
kubectl --context "kind-$name" get nodes
