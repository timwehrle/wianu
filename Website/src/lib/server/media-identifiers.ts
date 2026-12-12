import { and, desc, eq, inArray, lt, sql } from 'drizzle-orm';
import type { PostgresJsDatabase } from 'drizzle-orm/postgres-js';
import { identifierMisses, mediaIdentifiers } from './schema.ts';

export function isLetterboxdId(id: unknown): id is string {
	return typeof id === 'string' && /^[a-zA-Z0-9]{1,128}$/.test(id);
}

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
		!ids.every(isLetterboxdId)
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
