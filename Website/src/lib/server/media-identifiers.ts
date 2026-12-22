import {
	isDisneyPlusId,
	isAppleTVId,
	isNetflixId,
	isPrimeVideoId,
	isHBOMaxId
} from './provider-ids.ts';
import { and, desc, eq, inArray, lt, sql } from 'drizzle-orm';
import type { PostgresJsDatabase } from 'drizzle-orm/postgres-js';
import {
	identifierMisses,
	mediaIdentifiers,
	providerLookups
} from './schema.ts';

export function isLetterboxdId(id: unknown): id is string {
	return typeof id === 'string' && /^[a-zA-Z0-9]{1,128}$/.test(id);
}

// Only providers registered here are exposed through either public endpoint.
const providers = new Map<string, (id: unknown) => boolean>([
	['letterboxd', isLetterboxdId],
	['disneyplus', isDisneyPlusId],
	['appletv', isAppleTVId],
	['netflix', isNetflixId],
	['primevideo', isPrimeVideoId],
	['hbomax', isHBOMaxId]
]);

export function parseLookup(input: unknown) {
	if (!input || typeof input !== 'object') {
		return;
	}

	const { provider, ids } = input as Record<string, unknown>;

	if (typeof provider !== 'string') {
		return;
	}

	const validId = providers.get(provider);

	if (
		!validId ||
		!Array.isArray(ids) ||
		ids.length < 1 ||
		ids.length > 500 ||
		!ids.every(validId)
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

export async function identifiersForMedia(
	db: PostgresJsDatabase,
	mediaType: 'movie' | 'tv',
	tmdbId: number
) {
	const { provider, externalId } = mediaIdentifiers;

	const rows = await db
		.select({ provider, externalId })
		.from(mediaIdentifiers)
		.where(
			and(
				eq(mediaIdentifiers.mediaType, mediaType),
				eq(mediaIdentifiers.tmdbId, tmdbId),
				inArray(provider, [...providers.keys()])
			)
		)
		.orderBy(provider, externalId);

	const result: Record<string, string[]> = {};

	for (const row of rows) {
		(result[row.provider] ??= []).push(row.externalId);
	}

	return result;
}

export async function recordMisses(
	db: PostgresJsDatabase,
	provider: string,
	ids: string[]
) {
	// The review queue accepts Letterboxd short codes only.
	if (provider !== 'letterboxd' || !ids.length) {
		return;
	}

	await db.transaction(async (tx) => {
		// Serialize miss batches so concurrent imports cannot exceed the shared cap.
		await tx.execute(
			sql`LOCK TABLE ${identifierMisses} IN SHARE ROW EXCLUSIVE MODE`
		);
		await tx
			.delete(identifierMisses)
			.where(lt(identifierMisses.lastSeen, sql`now() - interval '90 days'`));

		await tx
			.insert(identifierMisses)
			.values(ids.map((externalId) => ({ provider, externalId })))
			.onConflictDoUpdate({
				target: [identifierMisses.provider, identifierMisses.externalId],
				set: {
					requests: sql`${identifierMisses.requests} + 1`,
					lastSeen: sql`now()`
				}
			});

		const overflow = tx
			.select({ externalId: identifierMisses.externalId })
			.from(identifierMisses)
			.where(eq(identifierMisses.provider, provider))
			.orderBy(
				sql`${desc(identifierMisses.lastSeen)} nulls last`,
				identifierMisses.externalId
			)
			.offset(10_000);

		await tx
			.delete(identifierMisses)
			.where(
				and(
					eq(identifierMisses.provider, provider),
					inArray(identifierMisses.externalId, overflow)
				)
			);
	});
}

export function isStreamingProvider(provider: string) {
	return provider !== 'letterboxd' && providers.has(provider);
}

export async function recordProviderLookup(
	db: PostgresJsDatabase,
	provider: string,
	mediaType: 'movie' | 'tv',
	tmdbId: number,
	matched: boolean
) {
	const missed = matched ? 0 : 1;

	// Existing keys cannot grow the table. Update them without serializing
	// unrelated clicks or walking the retention index to the 10,000th row.
	const updated = await db.execute(sql`
		WITH expired AS (
			DELETE FROM ${providerLookups} WHERE last_seen < now() - interval '90 days'
		)
		UPDATE ${providerLookups}
		SET requests = requests + 1, misses = misses + ${missed}, last_seen = now()
		WHERE provider = ${provider} AND media_type = ${mediaType} AND tmdb_id = ${tmdbId}
		  AND last_seen >= now() - interval '90 days'
	`);

	if (updated.count) {
		return;
	}

	// Concurrent first lookups can race. Serialize new keys and keep the upsert.
	await db.transaction(async (tx) => {
		await tx.execute(
			sql`LOCK TABLE ${providerLookups} IN SHARE ROW EXCLUSIVE MODE`
		);
		await tx.execute(sql`
			INSERT INTO ${providerLookups} (provider, media_type, tmdb_id, misses)
			VALUES (${provider}, ${mediaType}, ${tmdbId}, ${missed})
			ON CONFLICT (provider, media_type, tmdb_id) DO UPDATE SET
				requests = provider_lookups.requests + 1,
				misses = provider_lookups.misses + excluded.misses,
				last_seen = now()
		`);
		await tx.execute(sql`
			DELETE FROM ${providerLookups}
			WHERE (provider, media_type, tmdb_id) IN (
				SELECT provider, media_type, tmdb_id FROM ${providerLookups}
				ORDER BY last_seen DESC NULLS LAST OFFSET 10000
			)
		`);
	});
}
