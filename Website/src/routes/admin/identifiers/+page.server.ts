import { fail, redirect } from '@sveltejs/kit';
import { isAdmin } from '#lib/server/admin-auth.js';
import { database } from '#lib/server/db.js';
import { reviewQueue, saveMatch } from '#lib/server/identifier-review.js';
import { isLetterboxdId } from '#lib/server/media-identifiers.js';
import { searchMedia } from '../search.js';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ cookies, url, fetch }) => {
	if (!isAdmin(cookies)) {
		redirect(303, '/admin');
	}

	const params = url.searchParams;
	const verified = params.get('view') === 'verified';
	const page = Number(params.get('page'));

	const index =
		Number.isSafeInteger(page) && page >= 0 && page < 1000000 ? page : 0;

	const queue = await reviewQueue(database(), verified, index);

	const selected = queue.items.find(
		(row) => row.externalId === params.get('id')
	);

	const query = params.get('q')?.trim() ?? '';
	const results = selected && query ? await searchMedia(fetch, query) : [];

	return {
		...queue,
		verified,
		index,
		selected,
		query,
		results:
			results?.map(({ key, title, releaseDate }) => ({
				key,
				title,
				year: releaseDate.slice(0, 4)
			})) ?? null
	};
};

export const actions: Actions = {
	default: async ({ cookies, request, fetch }) => {
		if (!isAdmin(cookies)) {
			redirect(303, '/admin');
		}

		const form = await request.formData();
		const id = form.get('id');
		const query = form.get('q');
		const previous = form.get('previous');

		if (
			!isLetterboxdId(id) ||
			typeof query !== 'string' ||
			typeof previous !== 'string'
		) {
			return fail(400, { message: 'Invalid review.' });
		}

		const candidates = await searchMedia(fetch, query);

		if (!candidates) {
			return fail(503, { message: 'TMDB search failed. Try again.' });
		}

		const key = form.get('match');
		const match = candidates.find((item) => item.key === key);

		if (!match) {
			return fail(400, { message: 'Search again and select a TMDB result.' });
		}

		const saved = await saveMatch(
			database(),
			id,
			match.type,
			match.id,
			previous
		);

		if (!saved) {
			return fail(409, {
				message: 'This entry changed. Reload the queue and review it again.'
			});
		}

		redirect(
			303,
			previous
				? '/admin/identifiers?view=verified&saved=1'
				: '/admin/identifiers?saved=1'
		);
	}
};
