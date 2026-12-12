import {
	reviewCounts,
	reviewQueue,
	saveMatch
} from '../src/lib/server/identifier-review.ts';
import assert from 'node:assert/strict';
import { drizzle } from 'drizzle-orm/postgres-js';
import { randomUUID } from 'node:crypto';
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
		const schema = sql('identifier_test_' + randomUUID());
		try {
			await sql`CREATE SCHEMA ${schema}`;
			await sql`SET search_path TO ${schema}`;
			const db = drizzle(sql);
			await sql.file('migrations/0000_identifiers.sql');
			await sql.file('migrations/0001_bound_identifier_misses.sql');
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
			await sql`UPDATE identifier_misses SET last_seen = now() - interval '91 days'`;
			await recordMisses(db, 'letterboxd', ['ab']);
			assert.deepEqual(
				Array.from(
					await sql`SELECT external_id, requests::int FROM identifier_misses`
				),
				[{ external_id: 'ab', requests: 1 }]
			);

			await sql`INSERT INTO identifier_misses (provider,external_id,last_seen)
				SELECT 'letterboxd','film' || n, now() - interval '1 day' FROM generate_series(1,9999) n`;
			await recordMisses(db, 'letterboxd', ['film1', 'new']);
			const [counts] = await sql`SELECT count(*)::int AS total,
				count(*) FILTER (WHERE external_id = 'new')::int AS added,
				count(*) FILTER (WHERE external_id = 'film1' AND requests = 2)::int AS refreshed
				FROM identifier_misses`;
			assert.deepEqual(counts, { total: 10000, added: 1, refreshed: 1 });
		} finally {
			await sql`DROP SCHEMA IF EXISTS ${schema} CASCADE`;
			await sql.end();
		}
	}
);

test(
	'reviewing a miss publishes the match and rejects stale corrections',
	{ skip: !url },
	async () => {
		if (!url) {
			return;
		}
		const sql = postgres(url, { max: 1 });
		const schema = sql('review_test_' + randomUUID());
		try {
			await sql`CREATE SCHEMA ${schema}`;
			await sql`SET search_path TO ${schema}`;
			const db = drizzle(sql);
			await sql.file('migrations/0000_identifiers.sql');
			await sql.file('migrations/0001_bound_identifier_misses.sql');
			await sql.file('migrations/0002_identifier_review.sql');
			await sql`GRANT USAGE ON SCHEMA ${schema} TO wianu_app`;
			await sql`SET ROLE wianu_app`;
			await recordMisses(db, 'letterboxd', ['ab', 'Ab']);
			await recordMisses(db, 'letterboxd', ['ab']);
			assert.equal((await reviewQueue(db, false, 0)).items[0].externalId, 'ab');
			assert.equal(await saveMatch(db, 'unknown', 'movie', 1, ''), false);
			assert.equal(await saveMatch(db, 'ab', 'movie', 1, ''), true);
			assert.equal(await saveMatch(db, 'ab', 'movie', 2, ''), false);
			assert.deepEqual(await reviewCounts(db), { pending: 1, verified: 1 });
			assert.deepEqual(
				(await reviewQueue(db, false, 0)).items.map((item) => item.externalId),
				['Ab']
			);
			assert.equal(await saveMatch(db, 'ab', 'tv', 3, 'movie/1'), true);
			assert.equal(await saveMatch(db, 'ab', 'movie', 4, 'movie/1'), false);
			assert.deepEqual((await reviewQueue(db, true, 0)).items, [
				{ externalId: 'ab', tmdbId: 3, mediaType: 'tv' }
			]);
			assert.deepEqual(
				await resolveIdentifiers(db, 'letterboxd', ['ab', 'Ab']),
				{ matches: { ab: { tmdbId: 3, mediaType: 'tv' } } }
			);
		} finally {
			await sql`RESET ROLE`;
			await sql`DROP SCHEMA IF EXISTS ${schema} CASCADE`;
			await sql.end();
		}
	}
);
