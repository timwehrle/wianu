import assert from 'node:assert/strict';
import { test } from 'node:test';
import { LoginAttempts } from '../src/lib/server/login-attempts.ts';

test('reserves attempts before password checks finish', () => {
	const attempts = new LoginAttempts();

	const reservations = Array.from({ length: 5 }, () =>
		attempts.begin('client', 1)
	);

	assert.ok(reservations.every(Boolean));
	assert.equal(attempts.begin('client', 1), undefined);

	for (const reservation of reservations) {
		if (reservation) {
			attempts.finish('client', reservation, false);
		}
	}

	assert.equal(attempts.begin('client', 15 * 60_000 + 1)?.count, 1);
});

test('successful login clears completed attempts but not checks still in flight', () => {
	const attempts = new LoginAttempts();
	const first = attempts.begin('client', 1);
	const second = attempts.begin('client', 1);

	assert.ok(first && second);
	attempts.finish('client', first, true);
	attempts.finish('client', second, false);
	assert.equal(attempts.begin('client', 1)?.count, 3);

	const other = attempts.begin('other', 1);

	assert.ok(other);
	attempts.finish('other', other, true);
	assert.equal(attempts.begin('other', 1)?.count, 1);
});

test('bounds tracked clients and frees expired entries', () => {
	const attempts = new LoginAttempts();

	for (let index = 0; index < 10_000; index++) {
		assert.ok(attempts.begin(String(index), 1));
	}

	assert.equal(attempts.begin('new', 1), undefined);
	assert.ok(attempts.begin('new', 15 * 60_000 + 1));
});
