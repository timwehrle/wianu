<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	import { resolve } from '$app/paths';
	import type { WeeklyMovie } from '#lib/weekly/types.js';
	import { SearchIcon } from '@lucide/svelte';

	let {
		idPrefix = 'weekly',
		selectedIds,
		atLimit,
		onAdd
	}: {
		idPrefix?: string;
		selectedIds: number[];
		atLimit: boolean;
		onAdd: (movie: WeeklyMovie) => void;
	} = $props();

	let query = $state('');
	let results = $state<WeeklyMovie[]>([]);
	let searching = $state(false);
	let searched = $state(false);
	let searchError = $state('');

	async function search(event: SubmitEvent) {
		event.preventDefault();
		if (!query.trim()) {
			return;
		}

		searching = true;
		searchError = '';
		try {
			const response = await fetch(
				`${resolve('v1/search/multi')}?query=${encodeURIComponent(query.trim())}`
			);

			if (!response.ok) {
				throw new Error('Search is unavailable right now.');
			}

			const body = await response.json();
			results = (body.results ?? [])
				.filter(
					(item: Record<string, unknown>) =>
						item.media_type === 'movie' && Number.isSafeInteger(item.id)
				)
				.map((item: Record<string, unknown>) => ({
					id: item.id as number,
					title: typeof item.title === 'string' ? item.title : 'Untitled',
					releaseDate:
						typeof item.release_date === 'string' ? item.release_date : '',
					overview: typeof item.overview === 'string' ? item.overview : '',
					posterPath:
						typeof item.poster_path === 'string' ? item.poster_path : null,
					backdropPath:
						typeof item.backdrop_path === 'string' ? item.backdrop_path : null
				}));
			searched = true;
		} catch (error) {
			searchError = error instanceof Error ? error.message : 'Search failed.';
		} finally {
			searching = false;
		}
	}
</script>

<section aria-labelledby={`${idPrefix}-film-search-title`}>
	<h2
		class="mb-6 text-heading-small"
		id={`${idPrefix}-film-search-title`}
	>
		Find a film
	</h2>
	<form
		class="mb-6"
		onsubmit={search}
	>
		<label
			class="mb-2 block font-semibold"
			for={`${idPrefix}-movie-search`}>Movie title</label
		>
		<div class="flex flex-wrap gap-2">
			<input
				class="min-h-(--control-size) rounded-none border border-line bg-paper px-5 py-3 text-ink focus-visible:outline-offset-0 min-w-0 flex-[1_1_12rem]"
				id={`${idPrefix}-movie-search`}
				bind:value={query}
				placeholder="Search by title"
			/>
			<Button
				type="submit"
				disabled={searching}
			>
				<SearchIcon
					size="var(--icon-size)"
					strokeWidth={1.5}
					aria-hidden="true"
				/>
				{searching ? 'Searching…' : 'Search'}
			</Button>
		</div>
	</form>
	{#if searchError}<p
			class="my-4 text-secondary"
			role="alert"
		>
			{searchError}
		</p>{/if}
	{#if searched && !searchError && results.length === 0}<p
			class="my-4 text-secondary"
		>
			No films found. Try another title.
		</p>{/if}
	{#if results.length > 0}
		<p class="mb-2 text-small font-semibold text-secondary">Search results</p>
		<ul
			class="list-none"
			aria-label="Search results"
		>
			{#each results as movie (movie.id)}
				<li
					class="grid grid-cols-[(--poster-thumbnail-width)_minmax(0,1fr)_auto] items-center gap-3 border-t border-line py-3"
				>
					{#if movie.posterPath}
						<img
							class="aspect-2/3 w-(--poster-thumbnail-width) bg-muted object-cover"
							src={resolve('/(api)/images/tmdb/[size]/[file]', {
								size: 'w92',
								file: movie.posterPath.slice(1)
							})}
							alt=""
							loading="lazy"
						/>
					{:else}
						<div
							class="aspect-2/3 w-(--poster-thumbnail-width) bg-muted"
							aria-hidden="true"
						></div>
					{/if}
					<div class="min-w-0">
						<h3
							class="wrap-anywhere font-sans text-body leading-(--leading-copy) font-semibold"
						>
							{movie.title}
						</h3>
						{#if movie.releaseDate}<p class="mt-1 text-small text-secondary">
								{movie.releaseDate.slice(0, 4)}
							</p>{/if}
					</div>
					<Button
						type="button"
						aria-label={selectedIds.includes(movie.id)
							? `${movie.title} added`
							: `Add ${movie.title}`}
						disabled={atLimit || selectedIds.includes(movie.id)}
						onclick={() => onAdd(movie)}
						>{selectedIds.includes(movie.id) ? 'Added' : 'Add'}</Button
					>
				</li>
			{/each}
		</ul>
	{/if}
</section>
