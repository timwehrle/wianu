import { drizzle } from 'drizzle-orm/postgres-js';
import { migrate } from 'drizzle-orm/postgres-js/migrator';
import postgres from 'postgres';

const url = process.env.MIGRATION_DATABASE_URL;

if (!url) {
	throw new Error('MIGRATION_DATABASE_URL is required');
}

const sql = postgres(url, { max: 1 });

try {
	await migrate(drizzle(sql), { migrationsFolder: './migrations' });
} finally {
	await sql.end();
}
