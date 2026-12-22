<script lang="ts">
	import { ArrowRightIcon } from '@lucide/svelte';
	import TextLink from '#lib/components/TextLink.svelte';
	import SearchFields from '../SearchFields.svelte';
	import Button from '#lib/components/Button.svelte';
	import { resolve } from '$app/paths';
	import { page } from '$app/state';
	import type { PageProps } from './$types';
	let { data, form }: PageProps = $props();
	const base = resolve('/admin/identifiers');
	let view = $derived(data.verified ? 'verified' : 'pending');

	function queue(index: number) {
		return base + '?view=' + view + '&page=' + index;
	}
</script>

<svelte:head><title>Identifiers · Wianu admin</title></svelte:head>
<h1 class="mb-group text-heading">Identifiers</h1>
<nav
	class="mb-block flex gap-group"
	aria-label="Letterboxd matches"
>
	<a
		href={base}
		aria-current={!data.verified ? 'page' : undefined}
		class="aria-[current=page]:font-semibold">Awaiting review</a
	>
	<a
		href={base + '?view=verified'}
		aria-current={data.verified ? 'page' : undefined}
		class="aria-[current=page]:font-semibold">Verified</a
	>
</nav>
{#if form?.message}<p
		role="alert"
		class="mb-stack"
	>
		{form.message}
	</p>
{:else if page.url.searchParams.has('saved')}<p
		role="status"
		class="mb-stack"
	>
		Match saved.
	</p>{/if}
<div class="grid items-start gap-block md:grid-cols-[minmax(15rem,1fr)_2fr]">
	<aside class="min-w-0">
		<h2 class="mb-stack font-semibold">
			{data.verified ? 'Recently verified' : 'Most requested'}
		</h2>
		{#each data.items as row (row.externalId)}
			<a
				href={queue(data.index) + '&id=' + encodeURIComponent(row.externalId)}
				aria-current={row.externalId === data.selected?.externalId
					? 'page'
					: undefined}
				class="flex justify-between gap-3 border-t border-line p-3 no-underline hover:bg-panel aria-[current=page]:bg-ink aria-[current=page]:text-paper"
			>
				<span class="font-mono break-all">{row.externalId}</span>
				<span class="shrink-0 text-small"
					>{'requests' in row
						? row.requests + ' requests'
						: row.mediaType + ' / ' + row.tmdbId}</span
				></a
			>
		{:else}<p>
				{data.verified
					? 'No matches yet.'
					: 'No identifiers waiting for review.'}
			</p>{/each}
		<div class="mt-stack flex gap-group">
			{#if data.index > 0}<a href={queue(data.index - 1)}>Previous</a>{/if}
			{#if data.hasMore}<a href={queue(data.index + 1)}>Next</a>{/if}
		</div>
	</aside>
	<section class="min-w-0 bg-surface p-6 md:p-8">
		{#if data.selected}
			{@const selected = data.selected}
			{@const previous =
				'tmdbId' in selected ? selected.mediaType + '/' + selected.tmdbId : ''}
			<h2 class="mb-stack text-heading-small break-all">
				<TextLink
					inline
					href={'https://boxd.it/' + selected.externalId}
					target="_blank"
					rel="noreferrer">boxd.it/{selected.externalId}</TextLink
				>
			</h2>
			{#if previous}<p class="mb-stack">
					Current match · <TextLink
						inline
						href={'https://www.themoviedb.org/' + previous}
						target="_blank"
						rel="noreferrer">{previous}</TextLink
					>
				</p>{/if}
			<p>
				Open Letterboxd and check the title and year before approving a match.
			</p>
			{#key selected.externalId}
				<form
					method="GET"
					action={base}
					class="my-6"
				>
					<input
						type="hidden"
						name="id"
						value={selected.externalId}
					/>
					<input
						type="hidden"
						name="page"
						value={data.index}
					/>
					<input
						type="hidden"
						name="view"
						value={view}
					/>
					<SearchFields
						label="Film or series title"
						value={data.query}
					/>
				</form>
			{/key}
			{#if data.results === null}<p role="alert">
					TMDB search failed. Try again.
				</p>
			{:else if data.query}
				<form method="POST">
					<input
						type="hidden"
						name="id"
						value={selected.externalId}
					/>
					<input
						type="hidden"
						name="previous"
						value={previous}
					/>
					<input
						type="hidden"
						name="q"
						value={data.query}
					/>
					{#each data.results as { key, title, year } (key)}
						<div
							class="flex flex-wrap items-center justify-between gap-stack border-t border-line py-4"
						>
							<div>
								<TextLink
									inline
									href={'https://www.themoviedb.org/' + key}
									target="_blank"
									rel="noreferrer">{title}</TextLink
								>
								<p class="text-small text-secondary">{year} · {key}</p>
							</div>
							<Button
								type="submit"
								name="match"
								value={key}
								disabled={key === previous}
								>{key === previous
									? 'Current'
									: previous
										? 'Replace match'
										: 'Approve'}</Button
							>
						</div>
					{:else}<p>No matches found. Try another title.</p>{/each}
				</form>
			{/if}
		{:else}
			<h2 class="mb-3 text-heading-small">
				Letterboxd <ArrowRightIcon
					class="inline-block align-middle"
					size="1em"
					strokeWidth={1.5}
					aria-hidden="true"
				/> TMDB
			</h2>
			<p>
				Select a code to {data.verified
					? 'check or correct its match'
					: 'review a match'}.
			</p>
		{/if}
	</section>
</div>
