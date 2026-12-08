#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require_commands kubectl git
root="$(cd "$(dirname "$0")/.." && pwd)"
placeholder='https://github.com/<GITHUB_USER>/<REPO_NAME>.git'
repo_url="${GITOPS_REPO_URL:-}"

if [[ -z "$repo_url" ]]; then
  configured_url="$(sed -n "s/^[[:space:]]*repoURL: '\([^']*\)'$/\1/p" "$root/argocd/app-dev.yaml")"
  if [[ -n "$configured_url" && "$configured_url" != "$placeholder" ]]; then
    repo_url="$configured_url"
  else
    repo_url="$(git -C "$root" remote get-url origin 2>/dev/null || true)"
  fi
fi

# Argo CD puede clonar un repo público por HTTPS aunque origin use SSH.
repo_url="${repo_url/#git@github.com:/https://github.com/}"
repo_url="${repo_url/#ssh://git@github.com//https://github.com/}"
repo_url="${repo_url%/}"
repo_url="${repo_url%.git}"
if [[ ! "$repo_url" =~ ^https://github\.com/[a-zA-Z0-9-]+/[a-zA-Z0-9_.-]+$ ]]; then
  printf 'Configura origin o GITOPS_REPO_URL con el repositorio público de GitHub.\n' >&2
  exit 1
fi
repo_url="$repo_url.git"

for manifest in project app-dev app-prod; do
  # El proyecto y sus aplicaciones deben compartir exactamente la misma URL.
  sed -E "s|https://github\.com/[^'[:space:]]+|$repo_url|g" "$root/argocd/$manifest.yaml" |
    kube -n argocd apply -f -
done

printf 'Aplicaciones registradas desde %s. Dev se sincroniza automáticamente.\n' "$repo_url"
kube -n argocd get applications.argoproj.io
