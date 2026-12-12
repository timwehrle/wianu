import { fail, redirect } from '@sveltejs/kit';
import {
	checkPassword,
	isAdmin,
	signIn,
	signOut
} from '#lib/server/admin-auth.js';
import { readWeekly, isoWeek } from '#lib/server/weekly.js';
import { database } from '#lib/server/db.js';
import { unresolvedIdentifiers, mediaIdentifiers } from '#lib/server/schema.js';
import { eq } from 'drizzle-orm';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ cookies, url }) => {
	if (!isAdmin(cookies)) {
		return { overview: null };
	}

	if (url.searchParams.has('week') || url.searchParams.has('new')) {
		redirect(303, '/admin/weekly' + url.search);
	}

	const { weeks } = await readWeekly();
	const currentWeek = isoWeek(new Date());
	let counts = null;

	try {
		counts = await Promise.all([
			database().$count(unresolvedIdentifiers),
			database().$count(
				mediaIdentifiers,
				eq(mediaIdentifiers.provider, 'letterboxd')
			)
		]);
	} catch {
		/* Weekly publishing remains available without PostgreSQL. */
	}

	return {
		overview: {
			currentWeek,
			published: weeks.some((issue) => issue.week === currentWeek),
			counts
		}
	};
};

export const actions: Actions = {
	login: async ({ cookies, request, url, getClientAddress }) => {
		const password = (await request.formData()).get('password');
		if (
			typeof password !== 'string' ||
			!(await checkPassword(password, getClientAddress()))
		) {
			return fail(401, {
				message: 'Incorrect password or admin access is not configured.'
			});
		}

		signIn(cookies, url.protocol === 'https:');
		redirect(303, '/admin');
	},

	logout: async ({ cookies }) => {
		signOut(cookies);
		redirect(303, '/admin');
	}
};
