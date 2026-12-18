import { error } from '@sveltejs/kit';
import { services } from '#lib/services.js';
import type { PageLoad } from './$types';

export const load: PageLoad = ({ params }) => {
	const service = services.find(({ slug }) => slug === params.service);
	if (!service) {
		error(404, 'Streaming service not found.');
	}

	return { service };
};
