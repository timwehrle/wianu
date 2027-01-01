import {
	createHmac,
	scrypt as scryptCallback,
	timingSafeEqual
} from 'node:crypto';
import { promisify } from 'node:util';

export const ADMIN_SESSION_SECONDS = 12 * 60 * 60;
const scrypt = promisify(scryptCallback);

function signature(
	value: string,
	secret: string,
	passwordHash: string
): string {
	return createHmac('sha256', secret)
		.update(value)
		.update('\0')
		.update(passwordHash)
		.digest('hex');
}

export async function verifyPasswordHash(
	password: string,
	storedHash: string
): Promise<boolean> {
	const parts = storedHash.split(':');

	if (parts.length !== 3 || parts[0] !== 'scrypt') {
		return false;
	}

	const salt = Buffer.from(parts[1], 'base64url');
	const expected = Buffer.from(parts[2], 'base64url');

	if (salt.length !== 16 || expected.length !== 32) {
		return false;
	}

	const actual = (await scrypt(password, salt, 32)) as Buffer;

	return timingSafeEqual(actual, expected);
}

export function createSessionToken(
	secret: string,
	passwordHash: string,
	now = Date.now()
): string {
	const expiry = String(now + ADMIN_SESSION_SECONDS * 1000);

	return `${expiry}.${signature(expiry, secret, passwordHash)}`;
}

export function verifySessionToken(
	token: string,
	secret: string,
	passwordHash: string,
	now = Date.now()
): boolean {
	const [expiry, mac] = token.split('.');

	if (!/^\d+$/.test(expiry ?? '') || !/^[a-f0-9]{64}$/.test(mac ?? '')) {
		return false;
	}

	const expiryTime = Number(expiry);

	if (
		!Number.isSafeInteger(expiryTime) ||
		expiryTime < now ||
		expiryTime > now + ADMIN_SESSION_SECONDS * 1000
	) {
		return false;
	}

	return timingSafeEqual(
		Buffer.from(mac, 'hex'),
		Buffer.from(signature(expiry, secret, passwordHash), 'hex')
	);
}
