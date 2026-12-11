import { and, eq, inArray, sql } from 'drizzle-orm';
import type { PostgresJsDatabase } from 'drizzle-orm/postgres-js';
import { identifierMisses, mediaIdentifiers } from './schema.ts';

export function parseLookup(input: unknown) {
	if (!input || typeof input !== 'object') {
		return;
	}
	const { provider, ids } = input as Record<string, unknown>;
	if (
		provider !== 'letterboxd' ||
		!Array.isArray(ids) ||
		ids.length < 1 ||
		ids.length > 500 ||
		!ids.every(
			(id) => typeof id === 'string' && /^[a-zA-Z0-9]{1,128}$/.test(id)
		)
	) {
		return;
	}

	return { provider, ids: [...new Set<string>(ids)] };
}

export async function resolveIdentifiers(
	db: PostgresJsDatabase,
	provider: string,
	ids: string[]
) {
	const rows = await db
		.select({
			externalId: mediaIdentifiers.externalId,
			tmdbId: mediaIdentifiers.tmdbId,
			mediaType: mediaIdentifiers.mediaType
		})
		.from(mediaIdentifiers)
		.where(
			and(
				eq(mediaIdentifiers.provider, provider),
				inArray(mediaIdentifiers.externalId, ids)
			)
		);
	return {
		matches: Object.fromEntries(
			rows.map(({ externalId, ...match }) => [externalId, match])
		)
	};
}

export async function recordMisses(
	db: PostgresJsDatabase,
	provider: string,
	ids: string[]
) {
	if (!ids.length) {
		return;
	}

	// Use a consistent lock order when concurrent imports overlap.
	await db
		.insert(identifierMisses)
		.values(ids.toSorted().map((externalId) => ({ provider, externalId })))
		.onConflictDoUpdate({
			target: [identifierMisses.provider, identifierMisses.externalId],
			set: { requests: sql`${identifierMisses.requests} + 1` }
		});
}
