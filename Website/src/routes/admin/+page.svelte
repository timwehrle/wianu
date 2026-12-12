<script lang="ts">
	import { ArrowRightIcon } from '@lucide/svelte';
	import { resolve } from '$app/paths';
	import Login from './Login.svelte';
	import type { PageProps } from './$types';
	let { data, form }: PageProps = $props();
</script>

<svelte:head><title>Overview - wianu admin</title></svelte:head>
{#if data.overview}
	{@const overview = data.overview}
	<h1 class="mb-8 text-heading">Overview</h1>
	<div class="grid gap-5 md:grid-cols-2">
		<a
			class="bg-surface p-8 no-underline hover:bg-panel"
			href={resolve('/admin/weekly')}
		>
			<h2 class="mb-6 text-heading-small">
				Weekly <ArrowRightIcon
					class="inline-block align-middle"
					size="1em"
					strokeWidth={1.5}
					aria-hidden="true"
				/>
			</h2>
			<p>
				{overview.currentWeek} · {overview.published
					? 'Published'
					: 'Awaiting publication'}
			</p>
		</a>
		<a
			class="bg-surface p-8 no-underline hover:bg-panel"
			href={resolve('/admin/identifiers')}
		>
			<h2 class="mb-6 text-heading-small">
				Identifiers <ArrowRightIcon
					class="inline-block align-middle"
					size="1em"
					strokeWidth={1.5}
					aria-hidden="true"
				/>
			</h2>
			<p>
				{overview.counts
					? `${overview.counts[0]} awaiting review · ${overview.counts[1]} verified`
					: 'Database unavailable'}
			</p>
		</a>
	</div>
{:else}
	<Login message={form?.message} />
{/if}
