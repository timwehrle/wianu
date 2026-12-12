import { ApiError, apiHandler } from '#lib/server/api.js';
import { database, databaseErrorFields } from '#lib/server/db.js';
import { log } from '#lib/server/log.js';
import { identifiersForMedia } from '#lib/server/media-identifiers.js';
import * as validate from '#lib/server/validation.js';
import type { RequestHandler } from './$types';

export const GET: RequestHandler = ({ locals, params }) =>
	apiHandler(async () => {
		const mediaType = validate.mediaType(params.mediaType);
		const id = Number(validate.mediaId(params.id));
		if (id > 2147483647) {
			throw new ApiError(
				400,
				'invalid_id',
				'Media ID exceeds the supported range.'
			);
		}

		try {
			const result = await identifiersForMedia(database(), mediaType, id);

			return Response.json(result, {
				headers: { 'cache-control': 'no-store' }
			});
		} catch (error) {
			log('error', 'identifier_lookup_failed', {
				request_id: locals.requestId,
				...databaseErrorFields(error)
			});

			throw new ApiError(
				503,
				'database_unavailable',
				'Identifier lookup is unavailable.'
			);
		}
	});
