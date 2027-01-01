import assert from 'node:assert/strict';
import { randomBytes, scryptSync } from 'node:crypto';
import { test } from 'node:test';
import {
	ADMIN_SESSION_SECONDS,
	createSessionToken,
	verifyPasswordHash,
	verifySessionToken
} from '../src/lib/server/admin-session.ts';
import { ApiError } from '../src/lib/server/api.ts';
import { TtlCache } from '../src/lib/server/cache.ts';
import { allowRequest } from '../src/lib/server/rate-limit.ts';
import {
	language,
	mediaId,
	mediaType,
	page,
	query,
	region,
	releaseYear
} from '../src/lib/server/validation.ts';

test('verifyPasswordHash validates scrypt hashes and rejects malformed inputs', async () => {
	const salt = randomBytes(16);
	const derived = scryptSync('correct-horse', salt, 32);
	const hash = `scrypt:${salt.toString('base64url')}:${derived.toString('base64url')}`;

	assert.equal(await verifyPasswordHash('correct-horse', hash), true);
	assert.equal(await verifyPasswordHash('wrong-horse', hash), false);
	assert.equal(
		await verifyPasswordHash('correct-horse', 'plain:abc:def'),
		false
	);
	assert.equal(
		await verifyPasswordHash('correct-horse', 'scrypt:short:short'),
		false
	);
});

test('admin session tokens verify, expire, and reject tampering or rotated credentials', () => {
	const secret = 'test-session-secret';
	const hash = 'scrypt:salt:hash';
	const now = 1_700_000_000_000;
	const token = createSessionToken(secret, hash, now);

	assert.equal(verifySessionToken(token, secret, hash, now + 1000), true);
	assert.equal(
		verifySessionToken(
			token,
			secret,
			hash,
			now + ADMIN_SESSION_SECONDS * 1000 + 1
		),
		false
	);
	assert.equal(verifySessionToken(token, secret, hash, now - 1000), false);
	assert.equal(verifySessionToken(token, 'other-secret', hash, now), false);
	assert.equal(verifySessionToken(token, secret, 'other-hash', now), false);
	assert.equal(verifySessionToken('not-a-token', secret, hash, now), false);
});

test('API validation helpers normalize valid values and reject invalid inputs', () => {
	assert.equal(query('  Dune  '), 'Dune');
	assert.throws(() => query('   '), ApiError);
	assert.throws(() => query('a'.repeat(201)), ApiError);

	assert.equal(page(null), 1);
	assert.equal(page('42'), 42);
	assert.throws(() => page('0'), ApiError);
	assert.throws(() => page('501'), ApiError);
	assert.throws(() => page('1a'), ApiError);

	assert.equal(language(null), undefined);
	assert.equal(language('en-US@rg=dezzzz'), 'en-US');
	assert.throws(() => language('en_US'), ApiError);

	assert.equal(region('DE'), 'DE');
	assert.throws(() => region('de'), ApiError);

	assert.equal(mediaType('movie'), 'movie');
	assert.equal(mediaType('tv'), 'tv');
	assert.throws(() => mediaType('person'), ApiError);

	assert.equal(mediaId('550'), '550');
	assert.throws(() => mediaId('0'), ApiError);
	assert.throws(() => mediaId('abc'), ApiError);

	assert.equal(releaseYear('2024'), '2024');
	assert.throws(() => releaseYear('1799'), ApiError);
	assert.throws(() => releaseYear('2201'), ApiError);
});

test('TtlCache caches hits, coalesces in-flight calls, and evicts oldest entries', async () => {
	const cache = new TtlCache<number>(2);
	let calls = 0;

	const [first, second] = await Promise.all([
		cache.getOrCreate('a', 60_000, async () => {
			calls += 1;
			await new Promise((resolve) => setTimeout(resolve, 10));

			return 1;
		}),
		cache.getOrCreate('a', 60_000, async () => {
			calls += 1;

			return 2;
		})
	]);

	assert.equal(calls, 1);
	assert.equal(first.status, 'miss');
	assert.equal(second.status, 'coalesced');
	assert.equal(second.value, 1);

	const hit = await cache.getOrCreate('a', 60_000, async () => 99);

	assert.equal(hit.status, 'hit');
	assert.equal(hit.value, 1);

	await cache.getOrCreate('b', 60_000, async () => 2);
	await cache.getOrCreate('c', 60_000, async () => 3);

	const evicted = await cache.getOrCreate('a', 60_000, async () => 4);

	assert.equal(evicted.status, 'miss');
	assert.equal(evicted.value, 4);
});

test('allowRequest enforces per-client burst limit', () => {
	const clientA = `rate-limit-test-a-${Date.now()}`;
	const clientB = `rate-limit-test-b-${Date.now()}`;

	for (let index = 0; index < 20; index++) {
		assert.equal(allowRequest(clientA), true);
	}

	assert.equal(allowRequest(clientA), false);
	assert.equal(allowRequest(clientB), true);
});
