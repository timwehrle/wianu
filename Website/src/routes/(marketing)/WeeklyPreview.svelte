<script lang="ts">
	import { resolve } from '$app/paths';
	import emblaCarouselSvelte from 'embla-carousel-svelte';
	import type { EmblaCarouselType } from 'embla-carousel';
	import { ArrowLeftIcon, ArrowRightIcon } from '@lucide/svelte';
	import type { WeeklyEntry, WeeklySelectionMovie } from '#lib/weekly/types.js';
	import { issueDate } from './weekly/utils';
	import Wordmark from '#lib/components/Wordmark.svelte';
	import Eyebrow from '#lib/components/Eyebrow.svelte';
	import TextLink from '#lib/components/TextLink.svelte';

	let {
		movies,
		selection
	}: { movies: WeeklySelectionMovie[]; selection: WeeklyEntry | null } =
		$props();

	let carousel: EmblaCarouselType | undefined = $state();
	let canScrollPrev = $state(false);
	let canScrollNext = $state(false);

	function initializeCarousel(event: CustomEvent<EmblaCarouselType>) {
		carousel = event.detail;

		const updateControls = () => {
			canScrollPrev = carousel?.canScrollPrev() ?? false;
			canScrollNext = carousel?.canScrollNext() ?? false;
		};

		carousel.on('select', updateControls).on('reInit', updateControls);
		updateControls();
	}
</script>

{#snippet filmCard(movie: WeeklySelectionMovie, lead: boolean)}
	<article class={lead ? '' : 'w-[85%] min-w-0 shrink-0 sm:w-[46%]'}>
		<a
			class="block text-inherit no-underline"
			href={resolve(`weekly#movie-${movie.id}`)}
		>
			{#if movie.backdropPath || movie.posterPath}
				<img
					draggable="false"
					class="aspect-video w-full object-cover"
					src={resolve('/(api)/images/tmdb/[size]/[file]', {
						size: lead ? 'w1280' : 'w780',
						file: (movie.backdropPath || movie.posterPath || '').slice(1)
					})}
					alt={`Still or artwork for ${movie.title}`}
					loading="lazy"
				/>
			{:else}<div class="aspect-video bg-white/10"></div>{/if}
			<div class="mt-stack flex items-baseline justify-between gap-stack">
				<h3 class="text-2xl">{movie.title}</h3>
				{#if movie.releaseDate}<Eyebrow
						as="span"
						class="text-white/65">{movie.releaseDate.slice(0, 4)}</Eyebrow
					>{/if}
			</div>
		</a>
		{#if lead && movie.reason}<p
				class="mt-stack max-w-xl leading-relaxed text-white/75"
			>
				{movie.reason}
			</p>{/if}
	</article>
{/snippet}

<section
	class="bg-ink py-(--space-section) text-paper"
	aria-labelledby="weekly-title"
>
	<div class="page-container">
		<div class="grid gap-block lg:grid-cols-12 lg:gap-group">
			<div class="lg:col-span-9 lg:col-start-4">
				<div class="flex flex-wrap items-end justify-between gap-group">
					<h2
						id="weekly-title"
						class="flex flex-wrap items-baseline gap-x-[round(nearest,0.2em,var(--spacing))] text-[clamp(3.5rem,8vw,8rem)] leading-none"
					>
						<span
							class="shrink-0"
							style="width: 2.54em"><Wordmark /></span
						>
						<span>weekly</span>
					</h2>
					{#if selection}<Eyebrow class="text-white/65">
							{issueDate(selection.week)}
						</Eyebrow>{/if}
				</div>
				<div
					class="mt-block flex flex-wrap items-end justify-between gap-group"
				>
					<p class="max-w-md text-lg/relaxed text-white/75">
						Five films worth your time, picked each week.
					</p>
					<TextLink href={resolve('weekly')}>Read the latest issue</TextLink>
				</div>
			</div>
		</div>
		{#if movies.length > 0}
			<div class="mt-16">
				{@render filmCard(movies[0], true)}
				{#if movies.length > 1}
					<div class="mt-10 flex items-center justify-between gap-stack">
						<Eyebrow class="text-white/65">More from this issue</Eyebrow>
						{#if carousel}
							<div class="flex items-center gap-1">
								<button
									class="cursor-pointer border-0 bg-transparent p-3 text-paper hover:text-white/65 focus-visible:outline-paper disabled:cursor-default disabled:text-white/25"
									type="button"
									aria-label="Previous films"
									aria-controls="weekly-film-row"
									disabled={!canScrollPrev}
									onclick={() => carousel?.scrollPrev()}
								>
									<ArrowLeftIcon
										size={20}
										strokeWidth={1.5}
										aria-hidden="true"
									/>
								</button>
								<button
									class="cursor-pointer border-0 bg-transparent p-3 text-paper hover:text-white/65 focus-visible:outline-paper disabled:cursor-default disabled:text-white/25"
									type="button"
									aria-label="Next films"
									aria-controls="weekly-film-row"
									disabled={!canScrollNext}
									onclick={() => carousel?.scrollNext()}
								>
									<ArrowRightIcon
										size={20}
										strokeWidth={1.5}
										aria-hidden="true"
									/>
								</button>
							</div>
						{/if}
					</div>
					<div
						id="weekly-film-row"
						class={carousel
							? 'mt-stack overflow-hidden'
							: 'mt-stack overflow-x-auto'}
						use:emblaCarouselSvelte={{
							plugins: [],
							options: {
								align: 'start',
								dragFree: true,
								breakpoints: {
									'(prefers-reduced-motion: reduce)': {
										duration: 0,
										dragFree: false
									}
								}
							}
						}}
						onemblaInit={initializeCarousel}
						role="region"
						aria-label="More films from this issue"
					>
						<div
							class="flex touch-pan-y touch-pinch-zoom gap-group pb-4"
							class:cursor-grab={!!carousel}
						>
							{#each movies.slice(1) as movie (movie.id)}
								{@render filmCard(movie, false)}
							{/each}
						</div>
					</div>
				{/if}
			</div>
			<p class="mt-10 text-xs text-white/65">
				Film information and imagery provided by TMDB.
			</p>
		{/if}
	</div>
</section>
