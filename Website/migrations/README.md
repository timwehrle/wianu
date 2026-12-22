# PostgreSQL migrations

Compose creates the database and roles on the first start of the PostgreSQL
volume. Keep the three database passwords with your backups. Changing them
in `.env` alone does not update an existing database.

Edit `src/lib/server/schema.ts`, then run from `Website`.

```sh
pnpm exec drizzle-kit generate --name=describe_change
pnpm exec drizzle-kit check
```

Commit the schema, SQL and metadata together. Deployments apply migrations
before starting the website. Keep changes compatible with the previous release.

To use the production migration runner locally, set `MIGRATION_DATABASE_URL`
in your environment or `.env` and run `pnpm db:migrate`.
