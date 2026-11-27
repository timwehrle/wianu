<script lang="ts">
	import { resolve } from '$app/paths';
	import type { WeeklyEntry, WeeklySelectionMovie } from '#lib/weekly/types.js';
	import TextLink from '#lib/components/TextLink.svelte';
	import WeeklyList from './WeeklyList.svelte';
	import { issueDate } from './weekly/utils';

	let {
		movies,
		selection
	}: { movies: WeeklySelectionMovie[]; selection: WeeklyEntry | null } =
		$props();
</script>

{#if movies.length > 0}
	<section
		class="weekly-preview"
		aria-labelledby="weekly-title"
	>
		<div class="page-container">
			<header class="weekly-heading">
				<div>
					<h2 id="weekly-title">Wianu <em>Weekly</em></h2>
					<p>Five films I think are worth watching, picked each week.</p>
				</div>
				{#if selection}<p class="issue-date">
						{issueDate(selection.week)}
					</p>{/if}
			</header>
			<WeeklyList {movies} />
			<div class="weekly-link">
				<TextLink href={resolve('weekly')}>Read the latest issue</TextLink>
			</div>
		</div>
	</section>
{/if}

<style lang="scss">
	.weekly-preview {
		padding-block: var(--space-fluid-xl);
		background-color: var(--background);
	}
	.weekly-heading {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: end;
		gap: var(--space-4);
		padding-top: var(--space-6);
		margin-bottom: var(--space-fluid-md);
	}
	.weekly-heading h2 {
		font-size: var(--text-heading-large);
	}
	.weekly-heading h2 em {
		color: var(--accent);
	}
	.weekly-heading p {
		margin-top: var(--space-3);
		color: var(--secondary-foreground);
	}
	.weekly-heading .issue-date {
		color: var(--muted-foreground);
		font-size: var(--text-small);
		white-space: nowrap;
	}
	.weekly-link {
		margin-top: var(--space-8);
	}
</style>
