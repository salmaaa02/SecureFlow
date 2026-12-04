# syntax=docker/dockerfile:1.7
# ---------------------------------------------------------------------------
# SecureFlow API - hardened multi-stage image
#   * build tools stay in the builder stage
#   * runs as an unprivileged, high UID user (10001)
#   * no shell needed at runtime, read-only root filesystem compatible
# Tip: pin the base image by digest in production
#   docker buildx imagetools inspect python:3.13-slim
# ---------------------------------------------------------------------------
FROM python:3.15-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build
COPY requirements.txt .
RUN python -m venv /opt/venv \
    && /opt/venv/bin/pip install --upgrade pip \
    && /opt/venv/bin/pip install -r requirements.txt

# ---------------------------------------------------------------------------
FROM python:3.15-slim AS runtime

ARG APP_VERSION=dev
LABEL org.opencontainers.image.title="secureflow-api" \
      org.opencontainers.image.description="Demo workload for the SecureFlow DevSecOps pipeline" \
      org.opencontainers.image.licenses="MIT"

ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION=${APP_VERSION}

# Apply OS security updates, then remove pip/setuptools from the system Python
# (not needed at runtime, frequent source of CVEs).
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 10001 app \
    && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

COPY --from=builder /opt/venv /opt/venv
RUN /opt/venv/bin/pip uninstall -y pip setuptools wheel || true
WORKDIR /srv
COPY --chown=root:root app ./app

USER 10001:10001
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2).status == 200 else 1)"]

ENTRYPOINT ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8080", "--no-server-header"]
