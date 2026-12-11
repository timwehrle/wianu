FROM node:24-bookworm-slim AS dependencies
WORKDIR /workspace
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY Website/package.json Website/
RUN corepack enable && pnpm --filter website... install --frozen-lockfile --ignore-scripts

FROM dependencies AS migrate
WORKDIR /workspace/Website
COPY Website/drizzle.config.ts ./
COPY Website/migrations ./migrations
CMD ["node_modules/.bin/drizzle-kit", "migrate"]

FROM dependencies AS build
COPY Website Website
RUN pnpm --filter website exec svelte-kit sync && pnpm --filter website build && \
    pnpm --filter website --prod --ignore-scripts deploy /release && \
    find /release/build -name '*.map*' -delete

FROM node:24-bookworm-slim AS website
WORKDIR /app
COPY --from=build /release/ ./
ENV NODE_ENV=production HOST=127.0.0.1 PORT=3001
USER node
CMD ["node", "build"]
