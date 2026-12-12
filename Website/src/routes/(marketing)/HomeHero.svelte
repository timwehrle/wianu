<script lang="ts">
	import { resolve } from '$app/paths';
	import type { WeeklyMovie } from '#lib/weekly/types.js';
	import { year } from './weekly/utils';
	import ScrollReveal from '#lib/components/ScrollReveal.svelte';
	import Eyebrow from '#lib/components/Eyebrow.svelte';
	import DownloadButton from './DownloadButton.svelte';
	import FeatureCard from './FeatureCard.svelte';

	let { movies }: { movies: WeeklyMovie[] } = $props();
	const featured = $derived(movies.find((movie) => movie.backdropPath));
</script>

<figure
	class="hero-backdrop relative isolate m-1 flex min-h-[66svh] items-end overflow-hidden bg-ink text-paper sm:m-3"
>
	{#if featured?.backdropPath}
		<img
			class="absolute inset-0 -z-10 h-full w-full object-cover"
			src={resolve('/(api)/images/tmdb/[size]/[file]', {
				size: 'w1280',
				file: featured.backdropPath.slice(1)
			})}
			alt=""
			fetchpriority="high"
		/>
	{:else}
		<enhanced:img
			class="absolute inset-0 -z-10 h-full w-full object-cover"
			src="#lib/assets/trip-to-the-moon-1902.jpg"
			alt="A production still from Georges Méliès's A Trip to the Moon"
			fetchpriority="high"
		/>
	{/if}
	<div class="absolute inset-0 -z-10 bg-black/55"></div>
	<div
		class="pointer-events-none absolute inset-0 -z-10 bg-[url(/textures/film-grain.svg)] opacity-35 mix-blend-soft-light"
		aria-hidden="true"
	></div>
	<div class="w-full px-(--page-gutter) pb-8 pt-32 sm:pb-10 sm:pt-40">
		<div class="grid items-end gap-10 lg:grid-cols-12 lg:gap-8">
			<h1
				id="home-title"
				class="max-w-5xl text-[clamp(3rem,7.5vw,8rem)] leading-[0.98] lg:col-span-8"
			>
				All your streaming.<br />One home.
			</h1>
			<div
				class="flex max-w-md flex-col items-start gap-7 lg:col-span-4 lg:justify-self-end"
			>
				<p class="text-lg leading-relaxed sm:text-2xl">
					Your streaming services, watchlist and a curated selection of films.
					Together in one native Mac app.
				</p>
				<DownloadButton light />
			</div>
		</div>
		<Eyebrow class="mt-16 text-white/80 sm:mt-24 text-right">
			{#if featured}
				<a
					class="text-inherit underline underline-offset-4"
					href={resolve(`weekly#movie-${featured.id}`)}
					>{featured.title}{featured.releaseDate
						? ` (${year(featured.releaseDate)})`
						: ''} · Wianu Weekly</a
				>
			{:else}
				<a
					class="text-inherit underline underline-offset-4"
					href="https://commons.wikimedia.org/wiki/File:M%C3%A9li%C3%A8s_Trip_to_the_Moon_cannon_still.jpg"
					target="_blank"
					rel="noopener noreferrer"
					>A Trip to the Moon (1902) · Georges Méliès · Wikimedia Commons</a
				>
			{/if}
		</Eyebrow>
	</div>
</figure>

<section
	class="page-container pt-16 sm:pt-24 lg:pt-32"
	aria-labelledby="home-title"
>
	<ScrollReveal
		><figure>
			<div class="-mr-(--page-gutter) overflow-hidden md:mr-0">
				<enhanced:img
					class="block h-auto w-full min-w-[45rem] max-w-none md:min-w-0"
					src="#lib/assets/wianu-home.png"
					alt="Wianu showing streaming services, Continue Watching, and a watchlist alongside Apple TV"
					loading="lazy"
				/>
			</div>
			<Eyebrow
				as="figcaption"
				class="mt-4"
			>
				<span>Wianu for macOS</span>
			</Eyebrow>
		</figure></ScrollReveal
	>
</section>

<section
	id="the-app"
	class="page-container scroll-mt-8 py-24 sm:py-36"
	aria-labelledby="features-title"
>
	<div class="grid border-t border-ink py-8 lg:grid-cols-12 lg:gap-6 lg:py-10">
		<h2
			id="features-title"
			class="max-w-4xl text-[clamp(2.8rem,6vw,6rem)] leading-[1.02] lg:col-span-9 lg:col-start-4"
		>
			Everything you want to watch, in its place.
		</h2>
	</div>
	<div class="grid gap-16 md:grid-cols-2 md:gap-8">
		<FeatureCard
			label="Your services and continue watching"
			title="Pick up where you left off."
			description="Your streaming sites and the shows and films you're watching, together in one sidebar and ready for next time."
		>
			{#snippet image()}
				<enhanced:img
					class="absolute inset-0 block h-full w-full object-cover"
					src="#lib/assets/wianu-continue-watching-1920.png"
					alt="Wianu's Continue Watching list alongside Apple TV"
					loading="lazy"
				/>
			{/snippet}
		</FeatureCard>
		<FeatureCard
			class="md:mt-16"
			label="Your watchlist"
			title="Keep something for later."
			description="Save the films you want to see. They'll be there when you have time to watch."
		>
			{#snippet image()}
				<enhanced:img
					class="absolute inset-0 block h-full w-full object-cover"
					src="#lib/assets/wianu-watchlist-1920.png"
					alt="Films saved to the Wianu watchlist alongside Apple TV"
					loading="lazy"
				/>
			{/snippet}
		</FeatureCard>
	</div>
</section>
