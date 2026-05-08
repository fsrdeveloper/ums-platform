# ── Build stage ───────────────────────────────────────────────────────────────
FROM node:20-alpine AS builder

WORKDIR /app

# Install dependencies first (cached layer)
COPY package*.json ./
RUN npm ci --ignore-scripts

# Copy source and build
# esbuild bundles + tree-shakes everything into a single dist/index.js
COPY . .
RUN npm run build

# ── Runtime stage ──────────────────────────────────────────────────────────────
# Lambda Node.js 20 runtime – minimal, official AWS base image
FROM public.ecr.aws/lambda/nodejs:20

# Copy only the built bundle – no node_modules, no source
COPY --from=builder /app/dist/index.js ${LAMBDA_TASK_ROOT}/index.js

# Source maps for readable stack traces in CloudWatch
COPY --from=builder /app/dist/index.js.map ${LAMBDA_TASK_ROOT}/index.js.map

CMD ["index.handler"]
