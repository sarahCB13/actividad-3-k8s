#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require_commands kubectl curl
port="${DEMO_PORT:-8000}"
log="$(mktemp)"
forward_pid=''

stop_forward() {
  if [[ -n "$forward_pid" ]]; then
    kill "$forward_pid" 2>/dev/null || true
    wait "$forward_pid" 2>/dev/null || true
    forward_pid=''
  fi
}

cleanup() {
  stop_forward
  rm -f -- "$log"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'Consultando http://127.0.0.1:%s/version cada 2 s. Pulsa Ctrl+C para terminar.\n' "$port"
while true; do
  if [[ -z "$forward_pid" ]] || ! kill -0 "$forward_pid" 2>/dev/null; then
    stop_forward
    if [[ -s "$log" ]] && grep -Eq 'unable to listen|address already in use' "$log"; then
      printf 'El puerto %s está ocupado. Prueba DEMO_PORT=8001.\n' "$port" >&2
      exit 1
    fi
    # Un port-forward apunta a un pod concreto. Al reemplazarlo vuelve a abrir el túnel.
    kubectl --context "$(kube_context)" -n micro-dev port-forward --address 127.0.0.1 \
      svc/micro-dev "$port:http" >"$log" 2>&1 &
    forward_pid=$!
  fi

  if grep -q 'Forwarding from' "$log" &&
    response="$(curl -fsS --max-time 2 "http://127.0.0.1:$port/version" 2>/dev/null)"; then
    printf '%s %s\n' "$(date +%H:%M:%S)" "$response"
  else
    printf '%s Esperando un pod de dev disponible...\n' "$(date +%H:%M:%S)"
  fi
  sleep 2
done
