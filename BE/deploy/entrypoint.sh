#!/bin/sh
set -eu

# Run Alembic schema migrations automatically before serving when DATABASE_URL is configured.
if [ "${RUN_MIGRATIONS:-true}" = "true" ] && [ -n "${DATABASE_URL:-}" ]; then
  echo "[davel-be] Running Alembic migrations to head..."
  python -m alembic -c BE/alembic.ini upgrade head
fi

PORT_TO_USE="${PORT:-8000}"
echo "[davel-be] Starting Uvicorn on 0.0.0.0:${PORT_TO_USE} (APP_MODE=${APP_MODE:-production}, PLANNER_PROCESS_WORKERS=${PLANNER_PROCESS_WORKERS:-2})..."
exec uvicorn BE.app.main:app \
  --host 0.0.0.0 \
  --port "${PORT_TO_USE}" \
  --proxy-headers \
  --forwarded-allow-ips="*"
