import { apiHandler } from '#lib/server/api.js';
import { cacheTtl, jsonResponse, tmdbGet } from '#lib/server/tmdb.js';
import { language, mediaId } from '#lib/server/validation.js';
import type { RequestHandler } from './$types';

export const GET: RequestHandler = ({ params, locals, url }) =>
	apiHandler(async () => {
		const id = mediaId(params.id);
		const requestedLanguage = language(url.searchParams.get('language'));
		const parameters = new URLSearchParams();

		if (requestedLanguage) {
			parameters.set('language', requestedLanguage);
		}

		return jsonResponse(
			await tmdbGet(
				`/tv/${id}`,
				parameters,
				`tv:${id}:${requestedLanguage ?? ''}`,
				cacheTtl.details,
				locals.requestId
			)
		);
	});
