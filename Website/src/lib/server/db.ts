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
