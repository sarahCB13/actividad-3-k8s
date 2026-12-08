FROM python:3.12-slim AS builder
WORKDIR /build

# La capa de dependencias se reutiliza cuando solo cambia el código.
COPY requirements.txt .
RUN python -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

# La etapa final conserva el entorno virtual y el código de ejecución.
FROM python:3.12-slim AS runtime
ARG APP_VERSION=0.1.0
ARG OCI_SOURCE=https://example.com/micro-tareas
ARG OCI_REVISION=unknown
LABEL org.opencontainers.image.title="micro-tareas" \
      org.opencontainers.image.source="${OCI_SOURCE}" \
      org.opencontainers.image.revision="${OCI_REVISION}"

ENV PATH="/opt/venv/bin:${PATH}" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION="${APP_VERSION}" \
    PORT=8000

WORKDIR /srv
COPY --from=builder /opt/venv /opt/venv
COPY app/ ./app/

# UID/GID numéricos permiten a Kubernetes verificar runAsNonRoot.
USER 10001:10001
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
    CMD ["python", "-c", "import os, urllib.request; urllib.request.urlopen('http://127.0.0.1:' + os.environ['PORT'] + '/health', timeout=2).close()"]
CMD ["python", "-m", "app.main"]
