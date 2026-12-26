#!/bin/sh
set -eu

# Normalize managed PostgreSQL URLs (Render, Neon, Supabase, Azure) to SQLAlchemy's psycopg3 dialect.
case "${DATABASE_URL:-}" in
  postgres://*)
    export DATABASE_URL="postgresql+psycopg://${DATABASE_URL#postgres://}"
    ;;
  postgresql://*)
    export DATABASE_URL="postgresql+psycopg://${DATABASE_URL#postgresql://}"
    ;;
esac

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
