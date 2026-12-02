import { apiHandler } from '#lib/server/api.js';
import { getMovie } from '#lib/server/weekly.js';
import { jsonResponse } from '#lib/server/tmdb.js';
import { language, mediaId } from '#lib/server/validation.js';
import type { RequestHandler } from './$types';

export const GET: RequestHandler = ({ params, locals, url }) =>
	apiHandler(async () =>
		jsonResponse(
			await getMovie(
				Number(mediaId(params.id)),
				locals.requestId,
				language(url.searchParams.get('language'))
			)
		)
	);
