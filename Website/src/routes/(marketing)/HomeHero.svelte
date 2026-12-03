<script lang="ts">
	import { resolve } from '$app/paths';
	import heroImage from '#lib/assets/trip-to-the-moon-1902.jpg';
	import ScrollReveal from '#lib/components/ScrollReveal.svelte';
</script>

<figure
	class="hero-backdrop relative isolate m-3 flex min-h-[calc(100svh-24px)] items-end overflow-hidden bg-ink text-paper"
>
	<img
		class="absolute inset-0 -z-10 h-full w-full object-cover"
		src={heroImage}
		alt="A production still from Georges Méliès's A Trip to the Moon"
		fetchpriority="high"
	/>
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
				<p class="text-lg leading-relaxed">
					Your streaming services, watchlist and a curated selection of films.
					Together in one native Mac app.
				</p>
				<a
					class="bg-paper px-6 py-4 text-sm text-ink no-underline hover:bg-panel"
					href={resolve('download')}
					data-sveltekit-reload
					target="_blank"
					rel="noopener noreferrer">Download for macOS 26+</a
				>
			</div>
		</div>
		<p class="eyebrow mt-16 text-white/80 sm:mt-24">
			<a
				class="text-inherit underline underline-offset-4"
				href="https://commons.wikimedia.org/wiki/File:M%C3%A9li%C3%A8s_Trip_to_the_Moon_cannon_still.jpg"
				target="_blank"
				rel="noopener noreferrer"
				>A Trip to the Moon (1902) · Georges Méliès · Wikimedia Commons</a
			>
		</p>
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
			<figcaption class="eyebrow mt-4">
				<span>Wianu for macOS</span>
			</figcaption>
		</figure></ScrollReveal
	>
</section>

<section
	id="the-app"
	class="page-container scroll-mt-8 py-24 sm:py-36"
	aria-labelledby="features-title"
>
	<div class="grid gap-8 border-t border-ink pt-5 lg:grid-cols-12 lg:gap-6">
		<p class="eyebrow lg:col-span-3">
			A little more watching.<br />A little less searching.
		</p>
		<h2
			id="features-title"
			class="max-w-4xl text-[clamp(2.8rem,6vw,6rem)] leading-[1.02] lg:col-span-9"
		>
			Everything you want to watch, in its place.
		</h2>
	</div>
	<div class="mt-20 grid gap-16 md:grid-cols-2 md:gap-8 lg:mt-32">
		<article class="border-t border-line pt-5">
			<div class="relative aspect-square overflow-hidden bg-panel">
				<enhanced:img
					class="absolute inset-0 block h-full w-full object-cover"
					src="#lib/assets/wianu-continue-watching-1920.png"
					alt="Wianu's Continue Watching list alongside Apple TV"
					loading="lazy"
				/>
			</div>
			<p class="eyebrow mt-8">Your services and continue watching</p>
			<h3 class="mt-5 text-3xl">Pick up where you left off.</h3>
			<p class="mt-4 max-w-sm leading-relaxed text-secondary">
				Your streaming sites and the shows and films you're watching, together
				in one sidebar and ready for next time.
			</p>
		</article>
		<article class="border-t border-line pt-5 md:mt-16">
			<div class="relative aspect-square overflow-hidden bg-panel">
				<enhanced:img
					class="absolute inset-0 block h-full w-full object-cover"
					src="#lib/assets/wianu-watchlist-1920.png"
					alt="Films saved to the Wianu watchlist alongside Apple TV"
					loading="lazy"
				/>
			</div>
			<p class="eyebrow mt-8">Your watchlist</p>
			<h3 class="mt-5 text-3xl">Keep something for later.</h3>
			<p class="mt-4 max-w-sm leading-relaxed text-secondary">
				Save the films you want to see. They'll be there when you have time to
				watch.
			</p>
		</article>
	</div>
</section>
