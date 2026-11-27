import { fail, redirect } from '@sveltejs/kit';
import { ApiError } from '#lib/server/api.js';
import {
	checkPassword,
	isAdmin,
	signIn,
	signOut
} from '#lib/server/admin-auth.js';
import {
	getMovie,
	isoWeek,
	publishWeekly,
	readWeekly
} from '#lib/server/weekly.js';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ cookies, locals, url }) => {
	if (!isAdmin(cookies)) {
		return { authenticated: false, selection: null, archive: [], movies: [] };
	}

	const archive = (await readWeekly()).weeks;

	const requestedWeek = url.searchParams.get('week');
	const creating = url.searchParams.get('new') === '1';
	const currentWeek = isoWeek(new Date());
	const selection = creating
		? null
		: requestedWeek
			? (archive.find((entry) => entry.week === requestedWeek) ?? null)
			: (archive[0] ?? null);

	return {
		authenticated: true,
		selection,
		archive,
		currentWeek,
		canCreate: !archive.some((entry) => entry.week === currentWeek),
		movies: selection
			? await Promise.all(
					selection.movieIds.map((id) =>
						getMovie(id, locals.requestId).then((movie) => ({
							...movie,
							backdropPath: selection.backdrops?.[id] ?? movie.backdropPath
						}))
					)
				)
			: []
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
	},

	save: async ({ cookies, request, locals }) => {
		if (!isAdmin(cookies)) {
			return fail(401, { message: 'Sign in again to publish.' });
		}

		const form = await request.formData();
		const ids = form.getAll('movieId').map((value) => Number(value));
		const reasons = form.getAll('reason');
		const backdrops = form.getAll('backdrop');
		const operation = form.get('operation');
		const week = form.get('week');
		if (
			operation !== 'publish' &&
			(operation !== 'update' ||
				typeof week !== 'string' ||
				!/^\d{4}-W(?:0[1-9]|[1-4]\d|5[0-3])$/.test(week))
		) {
			return fail(400, { message: 'Choose an issue to edit.' });
		}

		try {
			await publishWeekly(
				ids,
				reasons,
				locals.requestId,
				backdrops,
				operation === 'update' && typeof week === 'string' ? week : undefined
			);
		} catch (error) {
			if (error instanceof ApiError) {
				return fail(error.status, { message: error.message });
			}
			throw error;
		}

		return {
			message:
				operation === 'update'
					? 'Issue changes saved.'
					: 'Weekly selection published.'
		};
	}
};
