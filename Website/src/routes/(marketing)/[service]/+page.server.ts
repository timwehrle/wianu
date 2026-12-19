import { fetchLatestWeekly } from '#lib/server/weekly.js';
import { error } from '@sveltejs/kit';
import { services } from '#lib/services.js';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ params, locals }) => {
	const service = services.find(({ slug }) => slug === params.service);
	if (!service) {
		error(404, 'Streaming service not found.');
	}

	const { movies } = await fetchLatestWeekly(locals.requestId);
	return { service, movies };
};
