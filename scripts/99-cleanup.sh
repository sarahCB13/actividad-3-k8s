#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require_commands kind docker
name="$(cluster_name)"
printf 'Eliminando el clúster kind %s y sus recursos locales.\n' "$name"
kind delete cluster --name "$name"
