<script lang="ts">
	import type { WeeklyEntry, WeeklySelectionMovie } from '#lib/weekly/types.js';
	import WeeklyArchive from './WeeklyArchive.svelte';
	import WeeklyCover from './WeeklyCover.svelte';
	import WeeklyFilm from './WeeklyFilm.svelte';

	let {
		movies,
		selection,
		archive
	}: {
		movies: WeeklySelectionMovie[];
		selection: WeeklyEntry | null;
		archive: WeeklyEntry[];
	} = $props();
</script>

<section
	class="bg-paper px-(--page-gutter) pt-(--page-top) pb-(--space-fluid-lg) text-ink"
	aria-labelledby="weekly-title"
>
	<WeeklyCover
		{selection}
		{archive}
		{movies}
	/>

	{#if movies.length === 0}
		<p
			class="mx-auto max-w-(--content-width) border-t border-line py-20 font-sans text-heading-small"
		>
			The next selection is coming soon.
		</p>
	{:else}
		<ol class="mx-auto max-w-(--content-width) list-none">
			{#each movies as movie, index (movie.id)}
				<WeeklyFilm
					{movie}
					{index}
				/>
			{/each}
		</ol>
	{/if}

	{#if archive.length > 1}
		<WeeklyArchive
			{archive}
			{selection}
		/>
	{/if}
</section>
