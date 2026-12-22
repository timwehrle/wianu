FROM node:24-bookworm-slim AS dependencies
WORKDIR /workspace
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY Website/package.json Website/
RUN corepack enable && pnpm --filter website... install --frozen-lockfile --ignore-scripts

FROM dependencies AS production
RUN pnpm --filter website --prod --ignore-scripts deploy /release

FROM dependencies AS build
COPY Website/tsconfig.json Website/vite.config.ts Website/
COPY Website/src Website/src
COPY Website/static Website/static
RUN pnpm --filter website exec svelte-kit sync && pnpm --filter website build && \
    find Website/build -name '*.map*' -delete

FROM node:24-bookworm-slim AS website
WORKDIR /app
COPY --from=production /release/ ./
COPY Website/scripts/migrate.mjs ./
COPY Website/migrations ./migrations
COPY --from=build /workspace/Website/build ./build
ENV NODE_ENV=production HOST=127.0.0.1 PORT=3001
USER node
CMD ["node", "build"]
