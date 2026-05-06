###############################################################################
# backend/Dockerfile — Production-hardened Python backend
###############################################################################

FROM python:3.11-slim AS base

# System deps (curl for healthcheck, build-essential for faiss/numpy)
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# ── Install Python dependencies (cached layer) ─────────────────────────────
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip \
 && pip install --no-cache-dir -r requirements.txt

# ── Copy application source ─────────────────────────────────────────────────
COPY main.py .

# ── Runtime setup ───────────────────────────────────────────────────────────
RUN mkdir -p uploads \
 && useradd -m -u 1001 appuser \
 && chown -R appuser:appuser /app

USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=5 \
    CMD curl -f http://localhost:8000/health || exit 1

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", \
     "--workers", "1", "--log-level", "info"]
