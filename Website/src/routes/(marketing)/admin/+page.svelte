<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	import { resolve } from '$app/paths';
	import type { WeeklyMovie, WeeklySelectionMovie } from '#lib/weekly/types.js';
	import { untrack } from 'svelte';
	import type { ActionData, PageData } from './$types';
	import FilmSearch from './FilmSearch.svelte';
	import SelectedFilms from './SelectedFilms.svelte';
	import WeeklyLogin from './WeeklyLogin.svelte';

	let { data, form }: { data: PageData; form: ActionData } = $props();
	let selected = $state<WeeklySelectionMovie[]>(
		untrack(() =>
			data.movies.map((movie) => ({
				...movie,
				reason: data.selection?.reasons[movie.id] ?? ''
			}))
		)
	);

	function addFilm(movie: WeeklyMovie) {
		if (selected.length < 5 && !selected.some((item) => item.id === movie.id)) {
			selected = [...selected, { ...movie, reason: '' }];
		}
	}

	function moveFilm(index: number, direction: number) {
		const target = index + direction;
		if (target < 0 || target >= selected.length) {
			return;
		}
		const next = [...selected];
		[next[index], next[target]] = [next[target], next[index]];
		selected = next;
	}

	function removeFilm(id: number) {
		selected = selected.filter((movie) => movie.id !== id);
	}

	function updateBackdrop(id: number, path: string | null) {
		selected = selected.map((movie) =>
			movie.id === id ? { ...movie, backdropPath: path } : movie
		);
	}

	function updateReason(id: number, reason: string) {
		selected = selected.map((movie) =>
			movie.id === id ? { ...movie, reason } : movie
		);
	}
</script>

<svelte:head>
	<title>Weekly editor - Wianu</title>
	<meta
		name="robots"
		content="noindex, nofollow"
	/>
</svelte:head>

<section class="weekly-admin page-frame">
	<header class="page-header">
		<div>
			<h1>Weekly</h1>
		</div>
		{#if data.authenticated}
			<div class="header-actions">
				<a
					href={resolve('weekly')}
					target="_blank"
					rel="noopener noreferrer">View Weekly ↗</a
				>
				<form
					method="POST"
					action="?/logout"
				>
					<Button type="submit">Sign out</Button>
				</form>
			</div>
		{/if}
	</header>

	{#if !data.authenticated}
		<WeeklyLogin message={form?.message} />
	{:else}
		<nav
			class="issues"
			aria-label="Weekly issues"
		>
			<div class="issues-heading">
				<h2>Issues</h2>
				{#if data.canCreate}<a
						class="new-issue"
						href={`${resolve('/(marketing)/admin')}?new=1`}
						data-sveltekit-reload>New issue</a
					>{/if}
			</div>
			<div class="issue-list">
				{#each data.archive as entry (entry.week)}
					<a
						href={`${resolve('/(marketing)/admin')}?week=${entry.week}`}
						data-sveltekit-reload
						aria-label={entry.week === data.currentWeek
							? `${entry.week}, current issue`
							: entry.week}
						aria-current={data.selection?.week === entry.week
							? 'page'
							: undefined}
						><span>{entry.week}</span>{#if entry.week === data.currentWeek}
							<span class="current-label">Current</span>{/if}</a
					>
				{/each}
				{#if data.archive.length === 0}<p>No issues published yet.</p>{/if}
			</div>
		</nav>
		<div class="editor-grid">
			<div class="selection-column">
				<SelectedFilms
					{selected}
					selection={data.selection}
					message={form?.message}
					onMove={moveFilm}
					onRemove={removeFilm}
					onReasonChange={updateReason}
					onBackdropChange={updateBackdrop}
				/>
			</div>
			<aside class="search-column">
				<FilmSearch
					selectedIds={selected.map((movie) => movie.id)}
					atLimit={selected.length === 5}
					onAdd={addFilm}
				/>
			</aside>
		</div>
	{/if}
</section>

<style lang="scss">
	@use '../../../styles/glass';

	.weekly-admin {
		max-width: 80rem;
	}

	.page-header {
		display: flex;
		justify-content: space-between;
		align-items: end;
		flex-wrap: wrap;
		gap: var(--space-6);
		padding-bottom: var(--space-8);
	}

	.page-header h1 {
		font-size: var(--text-heading);
		margin-block: var(--space-2);
	}

	.header-actions {
		display: flex;
		align-items: center;
		gap: var(--space-6);
	}

	.header-actions a {
		color: inherit;
		text-underline-offset: 0.2em;
	}

	.issues {
		padding: var(--space-6);
		background: var(--surface);
		border-radius: var(--space-4);
	}

	.issues-heading {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		gap: var(--space-4);
		align-items: center;
	}

	.issues-heading h2 {
		font-family: var(--font-sans);
		font-size: var(--text-body);
		font-weight: var(--weight-semibold);
	}

	.new-issue {
		color: var(--accent-text);
		font-weight: var(--weight-semibold);
		text-underline-offset: 0.2em;
	}

	.issue-list {
		display: flex;
		flex-wrap: wrap;
		gap: var(--space-2);
		margin-top: var(--space-4);
	}

	.issue-list a {
		@include glass.surface(0 6px 18px #00000014);
		display: inline-flex;
		align-items: center;
		gap: var(--space-2);
		min-height: var(--control-size);
		padding: var(--space-2) var(--space-4);
		border-radius: 999px;
		text-decoration: none;
		transition: background-color 150ms;
	}

	.issue-list a:hover:not([aria-current]) {
		background: glass.$hover-background;
	}

	.issue-list a[aria-current] {
		background: var(--action-background);
		color: var(--action-foreground);
	}

	.issue-list a[aria-current]:hover {
		background: #a92f24;
	}

	@media (prefers-reduced-motion: reduce) {
		.issue-list a {
			transition: none;
		}
	}

	.issue-list .current-label {
		font-size: var(--text-small);
		opacity: 0.75;
	}

	.editor-grid {
		display: grid;
		gap: var(--space-12);
		margin-top: var(--space-12);
	}

	.selection-column,
	.search-column {
		min-width: 0;
	}

	.search-column {
		padding: var(--space-6);
		background: var(--surface);
		border-radius: var(--space-4);
		align-self: start;
	}

	@include at-least(large) {
		.editor-grid {
			grid-template-columns: minmax(0, 1.4fr) minmax(18rem, 0.8fr);
			gap: var(--space-fluid-md);
		}
	}
</style>
