import { ApiError, apiHandler } from '#lib/server/api.js';
import { log } from '#lib/server/log.js';
import { database, databaseErrorFields } from '#lib/server/db.js';
import {
	parseLookup,
	recordMisses,
	resolveIdentifiers
} from '#lib/server/media-identifiers.js';
import type { RequestHandler } from './$types';

export const POST: RequestHandler = ({ request, locals }) =>
	apiHandler(async () => {
		if (
			request.headers
				.get('content-type')
				?.split(';')[0]
				.trim()
				.toLowerCase() !== 'application/json'
		) {
			throw new ApiError(
				415,
				'invalid_content_type',
				'Expected application/json.'
			);
		}

		const lookup = parseLookup(await request.json().catch(() => null));

		if (!lookup) {
			throw new ApiError(
				400,
				'invalid_request',
				'Provide a supported provider and 1 to 500 valid IDs for that provider.'
			);
		}

		try {
			const result = await resolveIdentifiers(
				database(),
				lookup.provider,
				lookup.ids
			);

			const missing = lookup.ids.filter(
				(id) => !Object.hasOwn(result.matches, id)
			);

			try {
				await recordMisses(database(), lookup.provider, missing);
			} catch (error) {
				log('error', 'identifier_misses_failed', {
					request_id: locals.requestId,
					...databaseErrorFields(error)
				});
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
