import { apiHandler, ApiError } from '#lib/server/api.js';
import { cacheTtl, jsonResponse, tmdbGet } from '#lib/server/tmdb.js';
import * as validate from '#lib/server/validation.js';
import type { RequestHandler } from './$types';

export const GET: RequestHandler = ({ locals, params, url }) =>
	apiHandler(async () => {
		const mediaType = validate.mediaType(params.mediaType);
		const region = validate.region(url.searchParams.get('region'));
		const providers = url.searchParams.get('providers') ?? '';
		const genres = url.searchParams.get('genres') ?? '';
		const keywords = url.searchParams.get('keywords') ?? '';
		const excludedGenres = url.searchParams.get('exclude_genres') ?? '';
		const runtime = url.searchParams.get('runtime');

		if (!region || !/^[1-9]\d*(\|[1-9]\d*){0,49}$/.test(providers)) {
			throw new ApiError(
				400,
				'invalid_providers',
				'A region and valid providers are required.'
			);
		}

		if (genres && !/^[1-9]\d*(\|[1-9]\d*){0,19}$/.test(genres)) {
			throw new ApiError(400, 'invalid_genres', 'Genres must be valid IDs.');
		}

		if (keywords && !/^[1-9]\d*(\|[1-9]\d*){0,19}$/.test(keywords)) {
			throw new ApiError(
				400,
				'invalid_keywords',
				'Keywords must be valid IDs.'
			);
		}

		if (
			excludedGenres &&
			!/^[1-9]\d*(\|[1-9]\d*){0,19}$/.test(excludedGenres)
		) {
			throw new ApiError(
				400,
				'invalid_genres',
				'Excluded genres must be valid IDs.'
			);
		}

		if (
			runtime &&
			(!/^\d+$/.test(runtime) || Number(runtime) < 1 || Number(runtime) > 500)
		) {
			throw new ApiError(
				400,
				'invalid_runtime',
				'Runtime must be between 1 and 500 minutes.'
			);
		}

		const parameters = new URLSearchParams({
			watch_region: region,
			with_watch_providers: providers,
			with_watch_monetization_types: 'flatrate|free|ads',
			include_adult: 'false',
			sort_by: 'popularity.desc',
			page: String(validate.page(url.searchParams.get('page')))
		});

		const language = validate.language(url.searchParams.get('language'));

		if (language) {
			parameters.set('language', language);
		}

		if (genres) {
			parameters.set('with_genres', genres);
		}

		if (keywords) {
			parameters.set('with_keywords', keywords);
		}

		if (excludedGenres) {
			parameters.set('without_genres', excludedGenres);
		}

		if (runtime) {
			parameters.set('with_runtime.lte', runtime);
		}

		return jsonResponse(
			await tmdbGet(
				`/discover/${mediaType}`,
				parameters,
				`discover:${mediaType}:${parameters.toString()}`,
				cacheTtl.details,
				locals.requestId
			)
		);
	});
