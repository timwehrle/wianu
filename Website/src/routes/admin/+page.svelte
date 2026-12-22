<script lang="ts">
	import { ArrowRightIcon } from '@lucide/svelte';
	import { resolve } from '$app/paths';
	import Login from './Login.svelte';
	import type { PageProps } from './$types';
	import { sections } from './sections.js';

	let { data, form }: PageProps = $props();
</script>

<svelte:head><title>Overview - wianu admin</title></svelte:head>
{#if data.overview}
	{@const { currentWeek, published, counts } = data.overview}
	{@const summaries = {
		'/admin/weekly': `${currentWeek} · ${published ? 'Published' : 'Awaiting publication'}`,
		'/admin/identifiers': counts
			? `${counts.pending} awaiting review · ${counts.verified} verified`
			: 'Database unavailable'
	}}
	<h1 class="mb-block text-heading">Overview</h1>
	<div class="grid gap-5 md:grid-cols-2">
		{#each sections as { path, title } (path)}
			<a
				class="bg-surface p-8 no-underline hover:bg-panel"
				href={resolve(path)}
			>
				<h2 class="mb-group text-heading-small">
					{title}
					<ArrowRightIcon
						class="inline-block align-middle"
						size="1em"
						strokeWidth={1.5}
						aria-hidden="true"
					/>
				</h2>
				<p>{summaries[path]}</p>
			</a>
		{/each}
	</div>
{:else}
	<Login message={form?.message} />
{/if}
