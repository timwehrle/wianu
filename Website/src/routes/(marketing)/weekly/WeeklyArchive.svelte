<script lang="ts">
	import { resolve } from '$app/paths';
	import type { WeeklyEntry } from '#lib/weekly/types.js';
	import { issueNumber, issueDate } from './utils';
	import ArchiveArtwork from './ArchiveArtwork.svelte';

	let {
		archive,
		selection
	}: { archive: WeeklyEntry[]; selection: WeeklyEntry | null } = $props();
</script>

<nav
	class="mx-auto max-w-(--content-width) border-t border-ink pt-(--space-section)"
	aria-label="Weekly archive"
>
	<h3 class="mb-8 text-heading-display">Previous issues</h3>
	<ul class="list-none">
		{#each archive as entry (entry.week)}
			<li class="border-t border-line last:border-b">
				<a
					class="group grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-4 py-4 text-ink no-underline focus-visible:outline-(length:--focus-width) focus-visible:outline-offset-(--focus-offset) focus-visible:outline-ink"
					href={resolve(`weekly?week=${entry.week}`)}
					aria-current={entry.week === selection?.week ? 'page' : undefined}
				>
					<ArchiveArtwork
						movieId={entry.movieIds[0]}
						backdropPath={entry.backdrops?.[entry.movieIds[0]]}
					/>
					<span class="flex min-w-0 flex-col gap-2">
						<span
							class="font-sans text-title leading-(--leading-heading) group-hover:underline group-hover:underline-offset-[0.15em]"
							>Issue {issueNumber(entry, archive)}</span
						>
						<span class="text-small leading-body text-secondary"
							>Week of {issueDate(entry.week)}</span
						>
					</span>
					<span class="text-right text-small leading-body text-secondary"
						>{entry.week === selection?.week
							? 'Viewing issue'
							: 'Read issue'}</span
					>
				</a>
			</li>
		{/each}
	</ul>
</nav>
