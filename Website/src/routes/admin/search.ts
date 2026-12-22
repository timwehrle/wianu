export async function searchMedia(fetcher: typeof fetch, query: string) {
	const response = await fetcher(
		'/v1/search/multi?' + new URLSearchParams({ query })
	);

	if (!response.ok) {
		return null;
	}

	const body: { results?: Record<string, unknown>[] } = await response.json();

	if (!Array.isArray(body?.results)) {
		return null;
	}

	return body.results.flatMap((item) => {
		const type = item?.media_type;
		const id = item?.id;

		if (
			(type !== 'movie' && type !== 'tv') ||
			typeof id !== 'number' ||
			!Number.isSafeInteger(id) ||
			id <= 0
		) {
			return [];
		}

		const title = type === 'movie' ? item.title : item.name;
		const date = type === 'movie' ? item.release_date : item.first_air_date;

		if (typeof title !== 'string' || !title.trim()) {
			return [];
		}

		return [
			{
				key: `${type}/${id}`,
				type,
				id,
				title,
				releaseDate: typeof date === 'string' ? date : '',
				overview: typeof item.overview === 'string' ? item.overview : '',
				posterPath:
					typeof item.poster_path === 'string' ? item.poster_path : null,
				backdropPath:
					typeof item.backdrop_path === 'string' ? item.backdrop_path : null
			} as const
		];
	});
}
