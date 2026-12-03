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
	<title>Admin - wianu</title>
	<meta
		name="robots"
		content="noindex, nofollow"
	/>
</svelte:head>

<section class="page-frame max-w-7xl">
	<header class="flex flex-wrap items-end justify-between gap-6 pb-8">
		<div>
			<h1 class="my-2 text-heading">weekly</h1>
		</div>
		{#if data.authenticated}
			<div
				class="flex items-center gap-6 [&_a]:text-inherit [&_a]:underline-offset-[0.2em]"
			>
				<a
					href={resolve('weekly')}
					target="_blank"
					rel="noopener noreferrer">View weekly ↗</a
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
			class="bg-surface p-6"
			aria-label="Weekly issues"
		>
			<div class="flex flex-wrap items-center justify-between gap-4">
				<h2 class="font-sans text-body font-semibold">Issues</h2>
				{#if data.canCreate}<a
						class="font-semibold text-ink underline-offset-[0.2em]"
						href={`${resolve('/(marketing)/admin')}?new=1`}
						data-sveltekit-reload>New issue</a
					>{/if}
			</div>
			<div class="mt-4 flex flex-wrap gap-2">
				{#each data.archive as entry (entry.week)}
					<a
						class="inline-flex min-h-(--control-size) items-center gap-2 border border-line bg-paper px-4 py-2 text-ink no-underline transition-colors hover:bg-panel aria-[current=page]:bg-ink aria-[current=page]:text-paper aria-[current=page]:hover:bg-secondary motion-reduce:transition-none"
						href={`${resolve('/(marketing)/admin')}?week=${entry.week}`}
						data-sveltekit-reload
						aria-label={entry.week === data.currentWeek
							? `${entry.week}, current issue`
							: entry.week}
						aria-current={data.selection?.week === entry.week
							? 'page'
							: undefined}
						><span>{entry.week}</span>{#if entry.week === data.currentWeek}
							<span class="text-small opacity-75">Current</span>{/if}</a
					>
				{/each}
				{#if data.archive.length === 0}<p>No issues published yet.</p>{/if}
			</div>
		</nav>
		<div
			class="mt-12 grid gap-12 min-[992px]:grid-cols-[minmax(0,1.4fr)_minmax(18rem,0.8fr)] min-[992px]:gap-(--space-fluid-md)"
		>
			<div class="min-w-0">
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
			<aside class="min-w-0 self-start bg-surface p-6">
				<FilmSearch
					selectedIds={selected.map((movie) => movie.id)}
					atLimit={selected.length === 5}
					onAdd={addFilm}
				/>
			</aside>
		</div>
	{/if}
</section>
