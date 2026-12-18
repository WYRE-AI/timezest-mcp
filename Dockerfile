FROM node:26-alpine AS builder

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install dependencies (no private registry needed — SDK is vendored in-repo)
RUN npm ci --ignore-scripts

# Copy source code
COPY . .

# Build the application
RUN npm run build

# Prune dev dependencies in builder stage (has auth)
RUN npm prune --omit=dev

# Production stage
FROM node:26-alpine

# Pull patched busybox (1.38.0-r13+) for CVE-2026-124747, CVE-2026-38753,
# CVE-2026-38755 and CVE-2025-60876; the node:26-alpine base still ships 1.38.0-r9
RUN apk upgrade --no-cache busybox busybox-binsh

WORKDIR /app

# Set production environment
ENV NODE_ENV=production
ENV AUTH_MODE=gateway
ENV MCP_HTTP_PORT=8080
# All interfaces inside the container when MCP_TRANSPORT=http. Startup still
# refuses to listen without a real CONDUIT_S2S_SECRET. MCP_ALLOW_INSECURE_DEV=1
# forces 127.0.0.1 even while this host is 0.0.0.0.
ENV MCP_HTTP_HOST=0.0.0.0

# Create non-root user
RUN addgroup -g 1001 -S mcp && adduser -u 1001 -S mcp -G mcp

# Copy built application and dependencies
COPY --from=builder /app/dist ./dist
COPY --from=builder /app/node_modules ./node_modules
COPY --from=builder /app/package.json ./
COPY --from=builder /app/manifest.json ./

# OCI label for GHCR repository linking
LABEL org.opencontainers.image.source=https://github.com/WYRE-AI/timezest-mcp
LABEL io.modelcontextprotocol.server.name="io.github.WYRE-AI/timezest-mcp"

# Switch to non-root user
USER mcp

# Expose HTTP port
EXPOSE 8080

# Start the server
CMD ["node", "dist/index.js"]