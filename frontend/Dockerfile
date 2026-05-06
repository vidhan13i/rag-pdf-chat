###############################################################################
# frontend/Dockerfile — Multi-stage build: Node build → Nginx serve
###############################################################################

# ── Stage 1: Build React app ────────────────────────────────────────────────
FROM node:20-alpine AS build

WORKDIR /app

# Copy manifests first (better layer caching)
COPY package.json ./
RUN npm install --silent

COPY . .

# REACT_APP_API_URL is intentionally left empty — Nginx proxies API calls,
# so the frontend always talks to the same origin (no CORS issues).
ARG REACT_APP_API_URL=""
ENV REACT_APP_API_URL=$REACT_APP_API_URL

RUN npm run build

# ── Stage 2: Serve with Nginx ────────────────────────────────────────────────
FROM nginx:1.27-alpine AS serve

# Copy built assets
COPY --from=build /app/build /usr/share/nginx/html

# Custom Nginx config (API proxy + SPA fallback)
COPY nginx.conf /etc/nginx/conf.d/default.conf

# Remove default nginx config
RUN rm -f /etc/nginx/conf.d/default.conf.bak

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
    CMD wget -qO- http://localhost/health || exit 1

CMD ["nginx", "-g", "daemon off;"]
