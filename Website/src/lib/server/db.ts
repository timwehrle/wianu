import { DATABASE_URL } from '$app/env/private';
import postgres from 'postgres';

let pool: postgres.Sql | undefined;

export function database() {
	if (!DATABASE_URL) {
		throw new Error('Missing DATABASE_URL');
	}

	return (pool ??= postgres(DATABASE_URL, {
		max: 5,
		connect_timeout: 5,
		idle_timeout: 20,
		connection: { statement_timeout: 5000 }
	}));
}

const connectionCodes = new Set([
	'ECONNREFUSED',
	'ETIMEDOUT',
	'ENOTFOUND',
	'ECONNRESET',
	'CONNECT_TIMEOUT'
]);

export function databaseErrorFields(error: unknown) {
	if (!DATABASE_URL) {
		return { category: 'missing_database_url' };
	}
	if (error instanceof postgres.PostgresError) {
		return { category: 'postgres', sqlstate: error.code };
	}
	if (
		error instanceof Error &&
		'code' in error &&
		typeof error.code === 'string' &&
		connectionCodes.has(error.code)
	) {
		return { category: 'connection', code: error.code };
	}
	return { category: 'unexpected_error' };
}
