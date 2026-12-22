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
	identifiersForMedia,
	recordProviderLookup,
	isStreamingProvider,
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

test('accepts six to eight digit Netflix IDs as strings only', () => {
	const provider = 'netflix';
	const ids = ['426589', '1040500', '80057281'];

	assert.deepEqual(parseLookup({ provider, ids }), { provider, ids });

	for (const id of [80057281, '12345', '123456789', '8005728x', ' 80057281']) {
		assert.equal(parseLookup({ provider, ids: [...ids, id] }), undefined);
	}
});

const hboMovie = 'f0a4f239-0b57-47e2-a39a-54fb96925e61';
const hboShow = '4f6b4985-2dc9-4ab6-ac79-d60f0860b0ac';

test('HBO Max accepts bare title UUIDs and rejects malformed batches', () => {
	const provider = 'hbomax';
	const ids = [hboMovie, hboShow];

	assert.deepEqual(parseLookup({ provider, ids }), { provider, ids });

	for (const id of [
		hboMovie.slice(1),
		hboShow.toUpperCase(),
		'movie/' + hboMovie,
		'entity-' + hboShow,
		'urn:hbo:series:GVU2cggagzYNJjhsJATwo',
		null
	]) {
		assert.equal(parseLookup({ provider, ids: [hboMovie, id] }), undefined);
	}
});

const primeId = '0N0CS0LQQGWVRXWT1EI6LATOWB';

test('Prime Video accepts only canonical detail IDs', () => {
	const provider = 'primevideo';

	assert.deepEqual(parseLookup({ provider, ids: [primeId] }), {
		provider,
		ids: [primeId]
	});

	for (const id of [
		'B07QQQ52B3',
		primeId.slice(1),
		primeId.toLowerCase(),
		'amzn1.dv.gti.84aa074e-d217-477f-9242-3e62c961c14b'
	]) {
		assert.equal(parseLookup({ provider, ids: [id] }), undefined);
	}
});

const appleId = 'umc.cmc.qrdx9s4xrk47f4taowt4tx82';
const disneyId = 'entity-e8896bfa-1052-41f7-ae2e-00255d77cf05';
const edition = 'entity-354e4deb-0eac-4a9b-8265-303c4293ee67';

test('validates the entire batch against the selected provider', () => {
	assert.deepEqual(parseLookup({ provider: 'appletv', ids: [appleId] }), {
		provider: 'appletv',
		ids: [appleId]
	});

	for (const id of [
		disneyId,
		appleId.slice(8),
		'umc.cmc.short',
		appleId + '00',
		appleId.toUpperCase()
	]) {
		assert.equal(
			parseLookup({ provider: 'appletv', ids: [appleId, id] }),
			undefined
		);
	}

	const provider = 'disneyplus';

	assert.deepEqual(parseLookup({ provider, ids: [disneyId, disneyId] }), {
		provider,
		ids: [disneyId]
	});

	for (const id of ['Ab', disneyId.slice(7), disneyId + '/', null, 1]) {
		assert.equal(parseLookup({ provider, ids: [disneyId, id] }), undefined);
	}

	assert.equal(
		parseLookup({ provider: 'letterboxd', ids: [disneyId] }),
		undefined
	);
	assert.equal(
		parseLookup({ provider: 'constructor', ids: ['Ab'] }),
		undefined
	);
});

test('only registered streaming providers can request tracking', () => {
	assert.equal(isStreamingProvider('letterboxd'), false);
	assert.equal(isStreamingProvider('internal'), false);
	assert.equal(isStreamingProvider('netflix'), true);
});

const url = process.env.TEST_DATABASE_URL;

test(
	'provider counts expire, stay bounded and separate movie and TV IDs',
	{ skip: !url },
	async () => {
		if (!url) {
			return;
		}

		const sql = postgres(url, { max: 1 });
		const schema = sql('lookup_test_' + randomUUID());

		try {
			await sql`CREATE SCHEMA ${schema}`;
			await sql`SET search_path TO ${schema}`;
			const db = drizzle(sql);

			await sql.file('migrations/0003_provider_lookups.sql');
			await sql`GRANT USAGE ON SCHEMA ${schema} TO wianu_app`;
			await sql`
				INSERT INTO provider_lookups(provider, media_type, tmdb_id, misses, last_seen)
				SELECT 'netflix', 'movie', i, 1, now() - interval '1 day'
				FROM generate_series(1, 10000) i
			`;
			await sql`SET ROLE wianu_app`;
			await recordProviderLookup(db, 'disneyplus', 'movie', 1, false);
			await recordProviderLookup(db, 'disneyplus', 'movie', 1, true);
			await recordProviderLookup(db, 'disneyplus', 'tv', 1, true);

			const [size] =
				await sql`SELECT count(*)::int AS total FROM provider_lookups`;

			assert.equal(size.total, 10000);

			const rows = await sql`
				SELECT media_type, requests::int, misses::int FROM provider_lookups
				WHERE provider = 'disneyplus' ORDER BY media_type
			`;

			assert.deepEqual(
				[...rows],
				[
					{ media_type: 'movie', requests: 2, misses: 1 },
					{ media_type: 'tv', requests: 1, misses: 0 }
				]
			);

			await sql`UPDATE provider_lookups SET last_seen = now() - interval '91 days' WHERE provider = 'disneyplus'`;
			await recordProviderLookup(db, 'disneyplus', 'movie', 1, true);

			const counts =
				await sql`SELECT requests::int, misses::int FROM provider_lookups WHERE provider='disneyplus'`;

			assert.deepEqual([...counts], [{ requests: 1, misses: 0 }]);
		} finally {
			await sql`RESET ROLE`;
			await sql`DROP SCHEMA IF EXISTS ${schema} CASCADE`;
			await sql.end();
		}
	}
);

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
			await sql`INSERT INTO media_identifiers (provider,external_id,tmdb_id,media_type,source)
				VALUES ('disneyplus',${disneyId},1,'movie','test'),
				('disneyplus',${edition},1,'movie','test'),
				('appletv',${appleId},1,'movie','test'),
				('netflix','80057281',1,'tv','test'),
				('primevideo',${primeId},1,'movie','test'),
				('hbomax',${hboMovie},1,'movie','test'),
				('hbomax',${hboShow},1,'tv','test'),
				('internal','secret',1,'movie','test')`;
			assert.deepEqual(await identifiersForMedia(db, 'movie', 1), {
				hbomax: [hboMovie],
				primevideo: [primeId],
				appletv: [appleId],
				letterboxd: ['Ab'],
				disneyplus: [edition, disneyId]
			});
			assert.deepEqual(await identifiersForMedia(db, 'tv', 1), {
				hbomax: [hboShow],
				netflix: ['80057281'],
				letterboxd: ['Cd']
			});
			assert.deepEqual(await identifiersForMedia(db, 'movie', 99), {});
			assert.deepEqual(await resolveIdentifiers(db, 'disneyplus', [disneyId]), {
				matches: { [disneyId]: { mediaType: 'movie', tmdbId: 1 } }
			});
			assert.deepEqual(await resolveIdentifiers(db, 'appletv', [appleId]), {
				matches: { [appleId]: { mediaType: 'movie', tmdbId: 1 } }
			});
			assert.deepEqual(
				await resolveIdentifiers(db, 'netflix', ['80057281', '123456']),
				{
					matches: { '80057281': { mediaType: 'tv', tmdbId: 1 } }
				}
			);
			assert.deepEqual(await resolveIdentifiers(db, 'primevideo', [primeId]), {
				matches: { [primeId]: { mediaType: 'movie', tmdbId: 1 } }
			});
			const unknownHboId = '00000000-0000-0000-0000-000000000000';

			assert.deepEqual(
				await resolveIdentifiers(db, 'hbomax', [
					hboMovie,
					hboShow,
					unknownHboId
				]),
				{
					matches: {
						[hboMovie]: { mediaType: 'movie', tmdbId: 1 },
						[hboShow]: { mediaType: 'tv', tmdbId: 1 }
					}
				}
			);
			await recordMisses(db, 'hbomax', [unknownHboId]);
			await recordMisses(db, 'netflix', ['123456']);
			await recordMisses(db, 'appletv', [appleId]);
			await recordMisses(db, 'disneyplus', [
				'entity-00000000-0000-0000-0000-000000000000'
			]);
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
