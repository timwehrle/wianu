import assert from 'node:assert/strict';
import { drizzle } from 'drizzle-orm/postgres-js';
import { test } from 'node:test';
import postgres from 'postgres';
import {
	recordMisses,
	parseLookup,
	resolveIdentifiers
} from '../src/lib/server/media-identifiers.ts';

test('accepts distinct case-sensitive short IDs in first-seen order', () => {
	const provider = 'letterboxd';
	assert.deepEqual(parseLookup({ provider, ids: ['Ab', 'ab', 'Ab'] }), {
		provider,
		ids: ['Ab', 'ab']
	});
	for (const ids of [
		null,
		[],
		[1],
		[''],
		['boxd.it/Ab'],
		['a'.repeat(129)],
		Array(501).fill('Ab')
	]) {
		assert.equal(parseLookup({ provider, ids }), undefined);
	}
	assert.equal(parseLookup({ provider: 'unknown', ids: ['Ab'] }), undefined);
});

const url = process.env.TEST_DATABASE_URL;
test(
	'resolves only the requested provider and IDs',
	{ skip: !url },
	async () => {
		if (!url) {
			return;
		}
		const sql = postgres(url, { max: 1 });
		try {
			await sql`BEGIN`;
			await sql`CREATE SCHEMA identifier_test`;
			await sql`SET LOCAL search_path TO identifier_test`;
			const db = drizzle(sql);
			await sql.file('migrations/0000_identifiers.sql');
			await sql`INSERT INTO media_identifiers (provider,external_id,tmdb_id,media_type,source)
			VALUES ('letterboxd','Ab',1,'movie','test'), ('imdb','Ab',2,'movie','test'),
			('letterboxd','Cd',1,'tv','test'), ('letterboxd','extra',3,'movie','test')`;
			assert.deepEqual(
				await resolveIdentifiers(db, 'letterboxd', [
					'ab',
					'Ab',
					'Cd',
					'constructor'
				]),
				{
					matches: {
						Ab: { tmdbId: 1, mediaType: 'movie' },
						Cd: { tmdbId: 1, mediaType: 'tv' }
					}
				}
			);
			await recordMisses(db, 'letterboxd', ['ab', 'constructor']);
			await recordMisses(db, 'letterboxd', ['ab']);
			assert.deepEqual(
				Array.from(
					await sql`SELECT external_id, requests::int FROM unresolved_identifiers ORDER BY external_id`
				),
				[
					{ external_id: 'ab', requests: 2 },
					{ external_id: 'constructor', requests: 1 }
				]
			);
			await sql`INSERT INTO media_identifiers (provider,external_id,tmdb_id,media_type,source)
				VALUES ('letterboxd','ab',4,'movie','test')`;
			assert.deepEqual(
				Array.from(await sql`SELECT external_id FROM unresolved_identifiers`),
				[{ external_id: 'constructor' }]
			);
		} finally {
			await sql`ROLLBACK`;
			await sql.end();
		}
	}
);
