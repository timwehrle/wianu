import { and, desc, eq, sql } from 'drizzle-orm';
import type { PostgresJsDatabase } from 'drizzle-orm/postgres-js';
import {
	mediaIdentifiers as matches,
	unresolvedIdentifiers as pending
} from './schema.ts';

export const pageSize = 25;

export async function reviewQueue(
	db: PostgresJsDatabase,
	verified: boolean,
	page: number
) {
	const rows = verified
		? await db
				.select({
					externalId: matches.externalId,
					tmdbId: matches.tmdbId,
					mediaType: matches.mediaType
				})
				.from(matches)
				.where(eq(matches.provider, 'letterboxd'))
				.orderBy(desc(matches.updatedAt), matches.externalId)
				.limit(pageSize + 1)
				.offset(page * pageSize)
		: await db
				.select()
				.from(pending)
				.orderBy(desc(pending.requests), pending.externalId)
				.limit(pageSize + 1)
				.offset(page * pageSize);
	return { items: rows.slice(0, pageSize), hasMore: rows.length > pageSize };
}

export async function saveMatch(
	db: PostgresJsDatabase,
	externalId: string,
	mediaType: 'movie' | 'tv',
	tmdbId: number,
	previous: string
) {
	const values = { mediaType, tmdbId, source: 'manual' };
	// Stale forms must never replace a match approved in another tab.
	const result = previous
		? await db
				.update(matches)
				.set({ ...values, updatedAt: sql`now()` })
				.where(
					and(
						eq(matches.provider, 'letterboxd'),
						eq(matches.externalId, externalId),
						sql`${matches.mediaType} || '/' || ${matches.tmdbId} = ${previous}`
					)
				)
				.returning({ id: matches.externalId })
		: await db.execute(sql`
        INSERT INTO ${matches} (provider, external_id, tmdb_id, media_type, source)
        SELECT provider, external_id, ${tmdbId}, ${mediaType}, 'manual'
        FROM ${pending} WHERE external_id = ${externalId}
        ON CONFLICT DO NOTHING RETURNING external_id
    `);
	return result.length === 1;
}
