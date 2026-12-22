<script lang="ts">
	import DownloadButton from './DownloadButton.svelte';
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

<HomeHero movies={data.movies} />
<WeeklyPreview
	movies={data.movies}
	selection={data.selection}
/>
<section
	class="page-container py-(--space-section)"
	aria-labelledby="download-title"
>
	<div class="grid border-t border-ink lg:grid-cols-12 lg:gap-group">
		<div class="lg:col-span-9 lg:col-start-4">
			<h2
				id="download-title"
				class="max-w-4xl py-8 text-[clamp(3.5rem,8vw,8rem)] leading-[0.95] lg:py-10"
			>
				Find your next<br />good watch.
			</h2>
			<div class="flex flex-wrap items-center justify-between gap-group">
				<p class="text-lg text-secondary">
					A better home for everything you watch.
				</p>
				<DownloadButton />
			</div>
		</div>
	</div>
</section>
