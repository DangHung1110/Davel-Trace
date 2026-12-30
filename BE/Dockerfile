# Production container for Davel-Trace Backend (FastAPI + OR-Tools CP-SAT + LightGBM + PMTiles).
# Compatible with Render, Azure Container Apps, AWS EC2/ECS, and Hugging Face Spaces (set PORT=7860).
# Build from repository root:
#   docker build -f BE/Dockerfile -t davel-trace-be .
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/app \
    PIP_NO_CACHE_DIR=1 \
    PORT=8000 \
    APP_MODE=production \
    PLANNER_PROCESS_WORKERS=2 \
    RUN_MIGRATIONS=true

WORKDIR /app

# libgomp1 is required by LightGBM on Debian slim; curl is used for container healthchecks.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libgomp1 curl \
    && rm -rf /var/lib/apt/lists/*

COPY BE/requirements.txt /app/BE/requirements.txt
RUN pip install --upgrade pip \
    && pip install -r /app/BE/requirements.txt

# Copy backend source, migrations, runtime eval/ML models, Đà Nẵng snapshot, PMTiles archive, and 3D map embed.
COPY BE/common.py /app/BE/common.py
COPY BE/alembic.ini /app/BE/alembic.ini
COPY BE/migrations /app/BE/migrations
COPY BE/app /app/BE/app
COPY BE/eval /app/BE/eval
COPY BE/ml /app/BE/ml
COPY BE/data /app/BE/data
COPY BE/deploy/entrypoint.sh /app/BE/deploy/entrypoint.sh
COPY data/danang.pmtiles /app/data/danang.pmtiles
COPY FE/web/map_embed.html /app/FE/web/map_embed.html

RUN sed -i 's/\r$//' /app/BE/deploy/entrypoint.sh \
    && chmod +x /app/BE/deploy/entrypoint.sh \
    && groupadd --system davel \
    && useradd --system --gid davel --home /app davel \
    && chown -R davel:davel /app

USER davel

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
    CMD curl -fsS "http://127.0.0.1:${PORT:-8000}/v1/health" || exit 1

ENTRYPOINT ["/app/BE/deploy/entrypoint.sh"]
