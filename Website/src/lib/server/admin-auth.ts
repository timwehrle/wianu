import {
	WEEKLY_ADMIN_PASSWORD_HASH,
	WEEKLY_SESSION_SECRET
} from '$app/env/private';
import type { Cookies } from '@sveltejs/kit';
import {
	ADMIN_SESSION_SECONDS,
	createSessionToken,
	verifyPasswordHash,
	verifySessionToken
} from './admin-session';
import { LoginAttempts } from './login-attempts';

const cookieName = 'wianu_admin';
const attempts = new LoginAttempts();

export async function checkPassword(
	password: string,
	client: string
): Promise<boolean> {
	const attempt = attempts.begin(client);

	if (!attempt) {
		return false;
	}

	const storedHash = WEEKLY_ADMIN_PASSWORD_HASH?.trim();
	const secret = WEEKLY_SESSION_SECRET?.trim();
	let valid = false;

	try {
		if (storedHash && secret) {
			valid = await verifyPasswordHash(password, storedHash);
		}

		return valid;
	} finally {
		attempts.finish(client, attempt, valid);
	}
}

export function isAdmin(cookies: Cookies): boolean {
	const secret = WEEKLY_SESSION_SECRET?.trim();
	const passwordHash = WEEKLY_ADMIN_PASSWORD_HASH?.trim();
	const token = cookies.get(cookieName);

	if (!secret || !passwordHash || !token) {
		return false;
	}

	return verifySessionToken(token, secret, passwordHash);
}

export function signIn(cookies: Cookies, secure: boolean): void {
	const secret = WEEKLY_SESSION_SECRET?.trim();
	const passwordHash = WEEKLY_ADMIN_PASSWORD_HASH?.trim();

	if (!secret || !passwordHash) {
		throw new Error('Weekly admin authentication is not configured');
	}

	cookies.set(cookieName, createSessionToken(secret, passwordHash), {
		path: '/',
		httpOnly: true,
		secure,
		sameSite: 'strict',
		maxAge: ADMIN_SESSION_SECONDS
	});
}

export function signOut(cookies: Cookies): void {
	cookies.delete(cookieName, { path: '/' });
}
