import { resolve } from '$app/paths';
import type {
	WeeklyArchive,
	WeeklyEntry,
	WeeklyMovie,
	WeeklySelectionMovie
} from './types';

function isRecord(value: unknown): value is Record<string, unknown> {
	return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isStringRecord(value: unknown): value is Record<string, string> {
	return (
		isRecord(value) &&
		Object.values(value).every((entry) => typeof entry === 'string')
	);
}

function parseWeeklyEntry(value: unknown): WeeklyEntry | null {
	if (!isRecord(value)) {
		return null;
	}

	if (
		typeof value.week !== 'string' ||
		!Array.isArray(value.movieIds) ||
		!value.movieIds.every((id) => typeof id === 'number') ||
		!isStringRecord(value.reasons) ||
		typeof value.updatedAt !== 'string'
	) {
		return null;
	}

	if (value.backdrops !== undefined && !isStringRecord(value.backdrops)) {
		return null;
	}

	return {
		week: value.week,
		movieIds: value.movieIds,
		reasons: value.reasons,
		...(value.backdrops ? { backdrops: value.backdrops } : {}),
		updatedAt: value.updatedAt
	};
}

function parseWeeklyArchive(value: unknown): WeeklyArchive {
	if (!isRecord(value) || !Array.isArray(value.weeks)) {
		throw new Error('Weekly selections response had an unexpected format.');
	}

	const weeks: WeeklyEntry[] = [];

	for (const item of value.weeks) {
		const entry = parseWeeklyEntry(item);

		if (!entry) {
			throw new Error('Weekly selections response had an unexpected format.');
		}

		weeks.push(entry);
	}

	return { weeks };
}

function parseWeeklyMovie(value: unknown): WeeklyMovie {
	if (
		!isRecord(value) ||
		typeof value.id !== 'number' ||
		typeof value.title !== 'string' ||
		typeof value.releaseDate !== 'string' ||
		typeof value.overview !== 'string' ||
		(value.posterPath !== null && typeof value.posterPath !== 'string') ||
		(value.backdropPath !== null && typeof value.backdropPath !== 'string')
	) {
		throw new Error('Movie details response had an unexpected format.');
	}

	return {
		id: value.id,
		title: value.title,
		releaseDate: value.releaseDate,
		overview: value.overview,
		posterPath: value.posterPath,
		backdropPath: value.backdropPath
	};
}

export async function fetchWeeklyArchive(
	fetch: typeof globalThis.fetch
): Promise<WeeklyArchive> {
	const response = await fetch(resolve('v1/weekly'));

	if (!response.ok) {
		throw new Error('Weekly selections are unavailable.');
	}

	return parseWeeklyArchive(await response.json());
}

export async function fetchWeeklyMovies(
	fetch: typeof globalThis.fetch,
	selection: WeeklyEntry | undefined
): Promise<WeeklySelectionMovie[]> {
	return loadWeeklyMovies(selection, async (id) => {
		const response = await fetch(resolve(`v1/movie/${id}`));

		if (!response.ok) {
			throw new Error('Movie details are unavailable.');
		}

		return parseWeeklyMovie(await response.json());
	});
}

export function loadWeeklyMovies(
	selection: WeeklyEntry | undefined,
	loadMovie: (id: number) => Promise<WeeklyMovie>
) {
	if (!selection) {
		return Promise.resolve([]);
	}

	return Promise.all(
		selection.movieIds.map(async (id) => {
			const movie = await loadMovie(id);

			return {
				...movie,
				backdropPath: selection.backdrops?.[id] ?? movie.backdropPath,
				reason: selection.reasons[id] ?? ''
			} satisfies WeeklySelectionMovie;
		})
	);
}
