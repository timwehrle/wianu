<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	import { resolve } from '$app/paths';
	import type { WeeklyMovie } from '#lib/weekly/types.js';
	import SearchFields from '../SearchFields.svelte';
	import { searchMedia } from '../search.js';

	let {
		selectedIds,
		atLimit,
		onAdd
	}: {
		selectedIds: number[];
		atLimit: boolean;
		onAdd: (movie: WeeklyMovie) => void;
	} = $props();

	const titleId = $props.id();
	let results = $state<WeeklyMovie[] | null>(null);
	let searching = $state(false);
	let searchError = $state('');

	async function search(
		event: SubmitEvent & { currentTarget: HTMLFormElement }
	) {
		event.preventDefault();

		const query = String(
			new FormData(event.currentTarget).get('q') ?? ''
		).trim();

		if (!query) {
			return;
		}

		searching = true;
		searchError = '';
		results = null;

		try {
			const media = await searchMedia(fetch, query);

			if (!media) {
				throw new Error('Search is unavailable right now.');
			}

			results = media.filter((item) => item.type === 'movie');
		} catch (error) {
			searchError = error instanceof Error ? error.message : 'Search failed.';
		} finally {
			searching = false;
		}
	}
</script>

<section aria-labelledby={titleId}>
	<h2
		class="mb-6 text-heading-small"
		id={titleId}
	>
		Find a film
	</h2>
	<form
		class="mb-6"
		onsubmit={search}
	>
		<SearchFields
			label="Movie title"
			{searching}
		/>
	</form>
	{#if searchError}<p
			class="my-4 text-secondary"
			role="alert"
		>
			{searchError}
		</p>{/if}
	{#if results?.length === 0}<p class="my-4 text-secondary">
			No films found. Try another title.
		</p>{/if}
	{#if results?.length}
		<p class="mb-2 text-small font-semibold text-secondary">Search results</p>
		<ul
			class="list-none"
			aria-label="Search results"
		>
			{#each results as movie (movie.id)}
				{@const added = selectedIds.includes(movie.id)}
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
							class="font-sans text-body leading-(--leading-copy) font-semibold wrap-anywhere"
						>
							{movie.title}
						</h3>
						{#if movie.releaseDate}<p class="mt-1 text-small text-secondary">
								{movie.releaseDate.slice(0, 4)}
							</p>{/if}
					</div>
					<Button
						type="button"
						aria-label={added ? `${movie.title} added` : `Add ${movie.title}`}
						disabled={atLimit || added}
						onclick={() => onAdd(movie)}>{added ? 'Added' : 'Add'}</Button
					>
				</li>
			{/each}
		</ul>
	{/if}
</section>
