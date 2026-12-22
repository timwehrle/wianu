<script lang="ts">
	import type { WeeklyEntry, WeeklySelectionMovie } from '#lib/weekly/types.js';
	import { issueNumber } from './utils';

	let {
		selection,
		archive,
		movies
	}: {
		selection: WeeklyEntry | null;
		archive: WeeklyEntry[];
		movies: WeeklySelectionMovie[];
	} = $props();
</script>

<header class="mx-auto max-w-(--content-width) pb-(--space-fluid-lg)">
	<div class="grid gap-block lg:grid-cols-12 lg:gap-group">
		<p class="font-mono text-small text-secondary lg:col-span-3">
			{selection ? issueNumber(selection, archive) : '—'} / {selection
				? selection.week.slice(0, 4)
				: new Date().getFullYear()}
		</p>
		<div class="lg:col-span-9">
			<h1
				id="weekly-title"
				class="text-[clamp(4.25rem,10vw,11rem)] leading-none"
			>
				weekly
			</h1>
			<p
				class="mt-group max-w-(--measure-copy) text-lead/relaxed text-secondary"
			>
				Five films worth your time.
			</p>
			{#if movies.length > 0}
				<nav
					class="mt-10"
					aria-label="Films in this issue"
				>
					<ol class="flex list-none flex-wrap gap-x-6 gap-y-1">
						{#each movies as movie, index (movie.id)}
							<li>
								<a
									href={`#movie-${movie.id}`}
									class="inline-flex items-baseline gap-related py-2 text-ink no-underline underline-offset-4 hover:underline focus-visible:outline-(length:--focus-width) focus-visible:outline-offset-(--focus-offset) focus-visible:outline-ink"
									><span class="font-mono text-small text-secondary"
										>{String(index + 1).padStart(2, '0')}</span
									>{movie.title}</a
								>
							</li>
						{/each}
					</ol>
				</nav>
			{/if}
		</div>
	</div>
</header>
