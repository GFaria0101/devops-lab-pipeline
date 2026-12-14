#!/usr/bin/env bash
# Gera tráfego na aplicação para popular os gráficos do Grafana e disparar alertas.
# Uso: ./scripts/load-test.sh [URL] [DURACAO_SEGUNDOS]
#   ./scripts/load-test.sh http://localhost:5000 120    (docker compose)
#   ./scripts/load-test.sh http://localhost:30080 300   (Kubernetes)
set -euo pipefail

URL="${1:-http://localhost:5000}"
DURATION="${2:-60}"
ENDPOINTS=("/" "/api/items" "/api/items/3" "/api/items/42" "/api/slow" "/api/flaky")

echo "Gerando carga em ${URL} por ${DURATION}s (Ctrl+C para parar)..."
end=$((SECONDS + DURATION))
count=0

while (( SECONDS < end )); do
  for _ in 1 2 3 4 5; do
    ep="${ENDPOINTS[RANDOM % ${#ENDPOINTS[@]}]}"
    curl -s -o /dev/null --max-time 3 "${URL}${ep}" &
  done
  wait
  count=$((count + 5))
  (( count % 100 == 0 )) && echo "  ${count} requisições enviadas"
done

echo "Concluído: ${count} requisições."
