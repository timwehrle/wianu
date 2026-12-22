import { sql } from 'drizzle-orm';
import { readFile } from 'node:fs/promises';
import { parseArgs } from 'node:util';
import { drizzle, type PostgresJsDatabase } from 'drizzle-orm/postgres-js';
import postgres from 'postgres';
import { mediaIdentifiers } from '../../src/lib/server/schema.ts';

type Provider = {
	key: string;
	query: string;
	normalizeId?: (id: string) => string;
	validId: (id: unknown) => boolean;
};

async function download(query: string) {
	const url = new URL('https://query.wikidata.org/sparql');

	url.searchParams.set('format', 'json');
	url.searchParams.set('query', query);

	const response = await fetch(url, {
		headers: { 'User-Agent': 'Wianu/1.0 (https://wianu.com)' },
		signal: AbortSignal.timeout(75000)
	});

	if (!response.ok) {
		throw new Error(`Wikidata returned HTTP ${response.status}`);
	}

	return response.json();
}

type Binding = Record<'property' | 'tmdb' | 'id', { value: string }>;
type Mapping = typeof mediaIdentifiers.$inferInsert;

export function wikidataMappings(provider: Provider, bindings: Binding[]) {
	const mappings = new Map<string, Mapping>();
	const ambiguous = new Set<string>();
	const invalid: string[] = [];

	for (const { property, tmdb, id } of bindings) {
		const mediaType =
			property.value === 'http://www.wikidata.org/prop/direct/P4947'
				? 'movie'
				: property.value === 'http://www.wikidata.org/prop/direct/P4983'
					? 'tv'
					: undefined;

		const externalId = provider.normalizeId?.(id.value) ?? id.value;
		const tmdbId = Number(tmdb.value);

		if (
			!mediaType ||
			!/^[1-9]\d*$/.test(tmdb.value) ||
			tmdbId > 2147483647 ||
			!provider.validId(externalId)
		) {
			invalid.push(externalId);
			continue;
		}

		// Different editions can share a TMDB ID. The reverse must be unambiguous.
		const existing = mappings.get(externalId);

		if (
			existing &&
			(existing.tmdbId !== tmdbId || existing.mediaType !== mediaType)
		) {
			ambiguous.add(externalId);
		}

		mappings.set(externalId, {
			provider: provider.key,
			externalId,
			tmdbId,
			mediaType,
			source: 'wikidata'
		});
	}

	for (const id of ambiguous) {
		mappings.delete(id);
	}

	return { rows: [...mappings.values()], invalid, ambiguous: [...ambiguous] };
}

export async function insertMappings(db: PostgresJsDatabase, rows: Mapping[]) {
	// Share one parsed batch between the insert and the conflict report.
	// The application role can only insert these five columns.
	const [result] = await db.execute<{
		inserted: number;
		conflicts: number;
		examples: Record<string, unknown>[];
	}>(sql`
		WITH proposed AS (
			SELECT * FROM jsonb_to_recordset(${JSON.stringify(rows)}::jsonb) AS mapping(
				provider text, "externalId" text, "tmdbId" integer, "mediaType" text, source text
			)
		), inserted AS (
			INSERT INTO ${mediaIdentifiers} (provider, external_id, tmdb_id, media_type, source)
			SELECT provider, "externalId", "tmdbId", "mediaType", source FROM proposed
			ON CONFLICT (provider, external_id) DO NOTHING
			RETURNING 1
		), conflicts AS (
			SELECT m.provider, m.external_id, m.media_type, m.tmdb_id,
				p."mediaType" AS proposed_type, p."tmdbId" AS proposed_id
			FROM ${mediaIdentifiers} m
			JOIN proposed p ON m.provider = p.provider AND m.external_id = p."externalId"
			WHERE (m.media_type, m.tmdb_id) <> (p."mediaType", p."tmdbId")
		)
		SELECT (SELECT count(*)::int FROM inserted) AS inserted,
			(SELECT count(*)::int FROM conflicts) AS conflicts,
			ARRAY(SELECT row_to_json(c) FROM conflicts c LIMIT 20) AS examples
	`);

	return result;
}

export async function runImport(provider: Provider) {
	const { values } = parseArgs({
		options: { write: { type: 'boolean' }, file: { type: 'string' } }
	});

	const data = values.file
		? JSON.parse(await readFile(values.file, 'utf8'))
		: await download(provider.query);

	const { rows, invalid, ambiguous } = wikidataMappings(
		provider,
		data.results.bindings
	);

	const movies = rows.filter((row) => row.mediaType === 'movie').length;

	console.log({
		provider: provider.key,
		movies,
		tv: rows.length - movies,
		invalid: invalid.length,
		ambiguous: ambiguous.length
	});

	if (invalid.length || ambiguous.length) {
		console.log({
			invalid: invalid.slice(0, 20),
			ambiguous: ambiguous.slice(0, 20)
		});
	}

	if (!movies || movies === rows.length) {
		throw new Error('Expected both movies and series from Wikidata');
	}

	if (values.write) {
		const url = process.env.DATABASE_URL;

		if (!url) {
			throw new Error('Missing DATABASE_URL');
		}

		const client = postgres(url, { max: 1, connect_timeout: 5 });

		try {
			const { inserted, conflicts, examples } = await insertMappings(
				drizzle(client),
				rows
			);

			console.log({
				inserted,
				existing: rows.length - inserted - conflicts,
				conflicts
			});

			if (conflicts) {
				console.warn('Skipped conflicting mappings', examples);
			}
		} finally {
			await client.end();
		}
	} else {
		console.log('Dry run. Pass --write to insert missing mappings.');
	}
}
