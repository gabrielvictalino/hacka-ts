#!/usr/bin/env bash
# Inicialização em produção (Render): aplica as migrações, sobe o worker de ingestão e a API
# no mesmo container, para que ambos compartilhem o disco de documentos (STORAGE_PATH).
# Se qualquer um dos processos parar, o container encerra e o Render o reinicia.
set -euo pipefail

mkdir -p "${STORAGE_PATH:-/data/documents}"
alembic -c backend/alembic.ini upgrade heads

python -m app.worker &
worker=$!

uvicorn app.main:app --app-dir backend --host 0.0.0.0 --port "${PORT:-8000}" \
  --proxy-headers --forwarded-allow-ips='*' &
api=$!

trap 'kill "$worker" "$api" 2>/dev/null || true' TERM INT
wait -n "$worker" "$api"
status=$?
kill "$worker" "$api" 2>/dev/null || true
exit "$status"
