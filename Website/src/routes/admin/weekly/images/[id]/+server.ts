import { apiHandler, ApiError } from '#lib/server/api.js';
import { isAdmin } from '#lib/server/admin-auth.js';
import { getMovieBackdrops } from '#lib/server/weekly.js';
import { jsonResponse } from '#lib/server/tmdb.js';
import type { RequestHandler } from './$types';

export const GET: RequestHandler = ({ cookies, params, locals }) =>
	apiHandler(async () => {
		if (!isAdmin(cookies)) {
			throw new ApiError(401, 'unauthorized', 'Admin sign in required.');
		}

		const id = Number(params.id);

		if (!Number.isSafeInteger(id) || id <= 0 || String(id) !== params.id) {
			throw new ApiError(400, 'invalid_movie', 'Invalid film ID.');
		}

		return jsonResponse({
			backdrops: await getMovieBackdrops(id, locals.requestId)
		});
	});
