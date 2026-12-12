import { fail, redirect } from '@sveltejs/kit';
import { isAdmin } from '#lib/server/admin-auth.js';
import { database } from '#lib/server/db.js';
import { reviewQueue, saveMatch } from '#lib/server/identifier-review.js';
import type { Actions, PageServerLoad } from './$types';

async function search(fetcher: typeof fetch, query: string) {
	const response = await fetcher(
		'/v1/search/multi?' + new URLSearchParams({ query })
	);
	if (!response.ok) {
		return null;
	}
	const body = (await response.json()) as {
		results: Record<string, unknown>[];
	};
	return body.results.flatMap((item) => {
		const type = item.media_type;
		if (type !== 'movie' && type !== 'tv') {
			return [];
		}
		const title = type === 'movie' ? item.title : item.name;
		const date = type === 'movie' ? item.release_date : item.first_air_date;
		if (
			typeof title !== 'string' ||
			typeof item.id !== 'number' ||
			!Number.isSafeInteger(item.id) ||
			item.id <= 0
		) {
			return [];
		}
		return [
			{
				id: item.id,
				type,
				title,
				year: typeof date === 'string' ? date.slice(0, 4) : ''
			}
		];
	});
}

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
	return {
		...queue,
		verified,
		index,
		selected,
		query,
		results: selected && query ? await search(fetch, query) : []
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
			typeof id !== 'string' ||
			!/^[a-zA-Z0-9]{1,128}$/.test(id) ||
			typeof query !== 'string' ||
			typeof previous !== 'string'
		) {
			return fail(400, { message: 'Invalid review.' });
		}
		const candidates = await search(fetch, query);
		const match = candidates?.find(
			(item) => item.type + '/' + item.id === form.get('match')
		);
		if (!match || (match.type !== 'movie' && match.type !== 'tv')) {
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
