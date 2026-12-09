# Imagem única para produção (Render): frontend compilado + API + worker de ingestão.
# O ambiente de desenvolvimento continua usando compose.yaml, backend/Dockerfile e frontend/Dockerfile.

FROM node:22-slim AS frontend
WORKDIR /app/frontend
COPY frontend/package*.json ./
RUN npm ci
COPY frontend ./
COPY packages /app/packages
RUN npm run build

FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PYTHONPATH=/app/backend
WORKDIR /app
COPY backend/requirements.txt backend/requirements.txt
RUN pip install --no-cache-dir -r backend/requirements.txt
COPY backend backend
COPY pyproject.toml ./
COPY scripts/start-render.sh scripts/start-render.sh
COPY --from=frontend /app/frontend/dist frontend/dist
RUN mkdir -p /data/documents && chmod +x scripts/start-render.sh
ENV FRONTEND_DIST=/app/frontend/dist
EXPOSE 8000
CMD ["scripts/start-render.sh"]
