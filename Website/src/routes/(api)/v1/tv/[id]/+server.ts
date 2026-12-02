import { apiHandler } from '#lib/server/api.js';
import { cacheTtl, jsonResponse, tmdbGet } from '#lib/server/tmdb.js';
import { mediaId } from '#lib/server/validation.js';
import type { RequestHandler } from './$types';

export const GET: RequestHandler = ({ params, locals }) =>
	apiHandler(async () => {
		const id = mediaId(params.id);
		return jsonResponse(
			await tmdbGet(
				`/tv/${id}`,
				new URLSearchParams(),
				`tv:${id}`,
				cacheTtl.details,
				locals.requestId
			)
		);
	});
