<script lang="ts">
	import { resolve } from '$app/paths';
	import HomeHero from './HomeHero.svelte';
	import WeeklyPreview from './WeeklyPreview.svelte';

	let { data } = $props();
</script>

<svelte:head>
	<title>wianu - All your streaming. One home.</title>
	<meta
		name="description"
		content="Your streaming services, watchlist and a curated selection of films. Together in one native Mac app."
	/>
</svelte:head>

<HomeHero />
<WeeklyPreview
	movies={data.movies}
	selection={data.selection}
/>
<section
	class="page-container py-24 sm:py-36"
	aria-labelledby="download-title"
>
	<div class="grid gap-8 border-t border-ink pt-5 lg:grid-cols-12 lg:gap-6">
		<p class="eyebrow lg:col-span-3">
			Made for the moments<br />you make time for
		</p>
		<div class="lg:col-span-9">
			<h2
				id="download-title"
				class="max-w-4xl text-[clamp(3.5rem,8vw,8rem)] leading-[0.95]"
			>
				Find your next<br />good watch.
			</h2>
			<div
				class="mt-10 flex flex-wrap items-center justify-between gap-6 sm:mt-16"
			>
				<p class="text-lg text-secondary">
					A better home for everything you watch.
				</p>
				<a
					class="download-button"
					href={resolve('download')}
					data-sveltekit-reload
					target="_blank"
					rel="noopener noreferrer">Download for macOS <span>26+</span></a
				>
			</div>
		</div>
	</div>
</section>
