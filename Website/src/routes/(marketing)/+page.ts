import { fetchWeeklyArchive, fetchWeeklyMovies } from '#lib/weekly/load.js';
import type { PageLoad } from './$types';

export const load: PageLoad = async ({ fetch }) => {
	try {
		const archive = await fetchWeeklyArchive(fetch);
		const selection = archive.weeks[0];
		return {
			selection: selection ?? null,
			movies: await fetchWeeklyMovies(fetch, selection)
		};
	} catch {
		return { selection: null, movies: [] };
	}
};
