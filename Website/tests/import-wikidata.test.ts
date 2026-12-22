import assert from 'node:assert/strict';
import { test } from 'node:test';
import { drizzle } from 'drizzle-orm/postgres-js';
import postgres from 'postgres';
import { disneyplus } from '../scripts/imports/disneyplus.ts';
import { primevideo } from '../scripts/imports/primevideo.ts';
import { netflix } from '../scripts/imports/netflix.ts';
import { appletv } from '../scripts/imports/appletv.ts';
import {
	wikidataMappings,
	insertMappings
} from '../scripts/imports/wikidata.ts';
import { mediaIdentifiers } from '../src/lib/server/schema.ts';

const first = 'entity-e8896bfa-1052-41f7-ae2e-00255d77cf05';
const second = 'entity-354e4deb-0eac-4a9b-8265-303c4293ee67';

function binding(id: string, tmdb = '277834', property = 'P4947') {
	return {
		id: { value: id },
		tmdb: { value: tmdb },
		property: { value: 'http://www.wikidata.org/prop/direct/' + property }
	};
}

test('retains distinct editions and rejects ambiguous or invalid IDs', () => {
	const editions = wikidataMappings(disneyplus, [
		binding(first),
		binding(second),
		binding(first)
	]);

	assert.deepEqual(
		editions.rows.map((row) => row.externalId),
		[first, second]
	);

	const result = wikidataMappings(disneyplus, [
		binding(first),
		binding(first, '277834', 'P4983'),
		binding(first),
		binding(second, '0'),
		binding(second, '2147483648'),
		binding('page-123')
	]);

	assert.deepEqual(result.rows, []);
	assert.deepEqual(result.ambiguous, [first]);
	assert.equal(result.invalid.length, 3);
});

test('imports Apple movie and series IDs and skips unrelated identifiers', () => {
	const movie = 'umc.cmc.qrdx9s4xrk47f4taowt4tx82';
	const show = 'umc.cmc.vtoh0mn0xn7t3c643xqonfzy';

	const { rows, invalid } = wikidataMappings(appletv, [
		binding(movie, '862'),
		binding(show, '97546', 'P4983'),
		binding(first),
		binding('tt23792708'),
		binding('https://tv.apple.com/movie/' + movie)
	]);

	assert.deepEqual(rows, [
		{
			provider: 'appletv',
			externalId: movie,
			tmdbId: 862,
			mediaType: 'movie',
			source: 'wikidata'
		},
		{
			provider: 'appletv',
			externalId: show,
			tmdbId: 97546,
			mediaType: 'tv',
			source: 'wikidata'
		}
	]);
	assert.equal(invalid.length, 3);
});

test('imports Netflix movie and show IDs as strings and rejects full URLs', () => {
	const { rows, invalid } = wikidataMappings(netflix, [
		binding('81458416', '661374'),
		binding('80057281', '66732', 'P4983'),
		binding('https://www.netflix.com/title/81458416')
	]);

	assert.deepEqual(rows, [
		{
			provider: 'netflix',
			externalId: '81458416',
			tmdbId: 661374,
			mediaType: 'movie',
			source: 'wikidata'
		},
		{
			provider: 'netflix',
			externalId: '80057281',
			tmdbId: 66732,
			mediaType: 'tv',
			source: 'wikidata'
		}
	]);
	assert.deepEqual(invalid, ['https://www.netflix.com/title/81458416']);
});

test('normalizes Prime Video GTIs before deduplication and conflict detection', () => {
	const gti = 'amzn1.dv.gti.84aa074e-d217-477f-9242-3e62c961c14b';
	const detail = '0N0CS0LQQGWVRXWT1EI6LATOWB';
	const show = '0TUVXIO58IUNEPNBF8363Z7YGL';

	const { rows, invalid } = wikidataMappings(primevideo, [
		binding(gti, '550'),
		binding(detail, '550'),
		binding(show, '84773', 'P4983'),
		binding('B07QQQ52B3'),
		binding(gti + '%3F'),
		binding(gti.slice(0, -1))
	]);

	assert.deepEqual(rows, [
		{
			provider: 'primevideo',
			externalId: detail,
			tmdbId: 550,
			mediaType: 'movie',
			source: 'wikidata'
		},
		{
			provider: 'primevideo',
			externalId: show,
			tmdbId: 84773,
			mediaType: 'tv',
			source: 'wikidata'
		}
	]);
	assert.equal(invalid.length, 3);

	const conflict = [binding(detail, '550'), binding(gti, '551')];

	for (const bindings of [conflict, [...conflict].reverse()]) {
		const result = wikidataMappings(primevideo, bindings);

		assert.deepEqual(result.rows, []);
		assert.deepEqual(result.ambiguous, [detail]);
	}
});

const url = process.env.TEST_DATABASE_URL;

test('repeated imports preserve existing matches', { skip: !url }, async () => {
	if (!url) {
		return;
	}

	const client = postgres(url, { max: 1 });
	const schema = client('wikidata_test_' + crypto.randomUUID());

	try {
		await client`CREATE SCHEMA ${schema}`;
		await client`SET search_path TO ${schema}`;
		await client.file('migrations/0000_identifiers.sql');
		const db = drizzle(client);

		const { rows } = wikidataMappings(disneyplus, [
			binding(first),
			binding(second, '456', 'P4983')
		]);

		await db
			.insert(mediaIdentifiers)
			.values({ ...rows[0], source: 'manual', tmdbId: 123 });
		await client`GRANT USAGE ON SCHEMA ${schema} TO wianu_app`;
		await client`GRANT SELECT, INSERT (provider, external_id, tmdb_id, media_type, source) ON media_identifiers TO wianu_app`;
		await client`SET ROLE wianu_app`;
		const initial = await insertMappings(db, rows);

		assert.equal(initial.inserted, 1);
		assert.equal(initial.conflicts, 1);
		assert.equal(initial.examples[0].external_id, first);
		assert.equal(initial.examples[0].tmdb_id, 123);
		assert.equal(initial.examples[0].proposed_id, 277834);
		const repeated = await insertMappings(db, rows);

		assert.equal(repeated.inserted, 0);
		assert.equal(repeated.conflicts, 1);

		const saved =
			await client`SELECT provider, tmdb_id, media_type, source FROM media_identifiers ORDER BY tmdb_id`;

		assert.deepEqual(
			[...saved],
			[
				{
					provider: 'disneyplus',
					tmdb_id: 123,
					media_type: 'movie',
					source: 'manual'
				},
				{
					provider: 'disneyplus',
					tmdb_id: 456,
					media_type: 'tv',
					source: 'wikidata'
				}
			]
		);
	} finally {
		await client`RESET ROLE`;
		await client`DROP SCHEMA IF EXISTS ${schema} CASCADE`;
		await client.end();
	}
});
