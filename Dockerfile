# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e
FROM node:26.15.0-bookworm-slim@sha256:4a5807762790d6e489c993634938788d597859e636be4c5219f4f3690119ba2f AS build

WORKDIR /app

RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential python3 \
  && rm -rf /var/lib/apt/lists/*

COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN npm install --prefix /opt/pnpm --no-audit --no-fund "$(node -p "require('./package.json').packageManager")"
ENV PATH="/opt/pnpm/node_modules/.bin:${PATH}"
RUN --mount=type=cache,id=pnpm,target=/pnpm/store \
  pnpm install --store-dir=/pnpm/store --frozen-lockfile

COPY tsconfig*.json vite.config.ts vitest.config.ts eslint.config.js ./
COPY scripts ./scripts
COPY src ./src
COPY tools ./tools
COPY sha3_wasm_bg.7b9ca65ddd.wasm ./

RUN pnpm lint \
  && pnpm typecheck \
  && pnpm test \
  && pnpm i18n:check \
  && pnpm build \
  && pnpm ops:check \
  && pnpm security:check \
  && pnpm prune --prod

FROM node:26.15.0-bookworm-slim@sha256:4a5807762790d6e489c993634938788d597859e636be4c5219f4f3690119ba2f AS runtime

ARG VCS_REF
LABEL org.opencontainers.image.revision="${VCS_REF}"

ENV NODE_ENV=production
ENV CHAT2API_HOST=0.0.0.0
ENV PORT=8080
ENV CHAT2API_DATABASE_PATH=/data/chat2api.sqlite
WORKDIR /app

# The digest-pinned base can trail Debian security fixes, so each release build
# applies the current bookworm-security updates. The gateway runs with node
# alone; the bundled npm and its dependencies are removed from the runtime.
RUN apt-get update \
  && apt-get upgrade -y --no-install-recommends \
  && apt-get install -y --no-install-recommends ca-certificates tini \
  && rm -rf /var/lib/apt/lists/* \
  && rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
  && groupadd --gid 10001 chat2api \
  && useradd --uid 10001 --gid chat2api --home-dir /nonexistent --shell /usr/sbin/nologin chat2api \
  && install -d -o chat2api -g chat2api -m 0700 /data

COPY --from=build --chown=root:root /app/package.json ./package.json
COPY --from=build --chown=root:root /app/node_modules ./node_modules
COPY --from=build --chown=root:root /app/dist ./dist
COPY --from=build --chown=root:root /app/scripts/backup-sqlite.mjs ./scripts/backup-sqlite.mjs

USER 10001:10001
EXPOSE 8080
VOLUME ["/data"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:8080/health/ready').then(r=>{if(!r.ok)process.exit(1)}).catch(()=>process.exit(1))"]

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["node", "dist/server/bootstrap.js"]
