#!/usr/bin/env bash
# Démarre la stack de monitoring. Usage : ./start.sh (depuis n'importe où).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

[ -f .env ] || echo "Avertissement : pas de .env (cp .env.example .env) — alertes Slack désactivées." >&2

docker compose up -d
echo "Par tunnel SSH : Grafana http://localhost:3000 | Prometheus http://localhost:9090 | Alertmanager http://localhost:9093 | Mailpit http://localhost:8025"
