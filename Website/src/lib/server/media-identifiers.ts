import type { Sql } from 'postgres';

interface Mapping {
	external_id: string;
	tmdb_id: number;
	media_type: 'movie' | 'tv';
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
		!ids.every(
			(id) => typeof id === 'string' && /^[a-zA-Z0-9]{1,128}$/.test(id)
		)
	) {
		return;
	}

	return { provider, ids: [...new Set<string>(ids)] };
}

export async function resolveIdentifiers(
	sql: Sql,
	provider: string,
	ids: string[]
) {
	const rows = await sql<Mapping[]>`
		SELECT external_id, tmdb_id, media_type
		FROM media_identifiers
		WHERE provider = ${provider} AND external_id IN ${sql(ids)}
	`;
	const matches = Object.fromEntries(
		rows.map((row) => [
			row.external_id,
			{ tmdbId: row.tmdb_id, mediaType: row.media_type }
		])
	);
	return {
		matches,
		unresolved: ids.filter((id) => !Object.hasOwn(matches, id))
	};
}
