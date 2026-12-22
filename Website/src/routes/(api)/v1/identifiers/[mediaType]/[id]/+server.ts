import { ApiError, apiHandler } from '#lib/server/api.js';
import { database, databaseErrorFields } from '#lib/server/db.js';
import { log } from '#lib/server/log.js';
import {
	identifiersForMedia,
	recordProviderLookup,
	isStreamingProvider
} from '#lib/server/media-identifiers.js';
import * as validate from '#lib/server/validation.js';
import type { RequestHandler } from './$types';

export const GET: RequestHandler = ({ locals, params, url }) =>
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

		const provider = url.searchParams.get('provider');

		if (provider !== null && !isStreamingProvider(provider)) {
			throw new ApiError(
				400,
				'invalid_provider',
				'Unsupported streaming provider.'
			);
		}

		try {
			const result = await identifiersForMedia(database(), mediaType, id);

			if (provider) {
				try {
					await recordProviderLookup(
						database(),
						provider,
						mediaType,
						id,
						Object.hasOwn(result, provider)
					);
				} catch (error) {
					log('error', 'provider_counter_failed', {
						request_id: locals.requestId,
						...databaseErrorFields(error)
					});
				}
			}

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
