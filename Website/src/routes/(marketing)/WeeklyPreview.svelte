<script lang="ts">
	import { resolve } from '$app/paths';
	import emblaCarouselSvelte from 'embla-carousel-svelte';
	import type { EmblaCarouselType } from 'embla-carousel';
	import { ArrowLeftIcon, ArrowRightIcon } from '@lucide/svelte';
	import type { WeeklyEntry, WeeklySelectionMovie } from '#lib/weekly/types.js';
	import { issueDate } from './weekly/utils';
	import Wordmark from '#lib/components/Wordmark.svelte';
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
			<div class="mt-4 flex items-baseline justify-between gap-4">
				<h3 class="text-2xl">{movie.title}</h3>
				{#if movie.releaseDate}<span class="eyebrow text-white/65"
						>{movie.releaseDate.slice(0, 4)}</span
					>{/if}
			</div>
		</a>
		{#if lead && movie.reason}<p
				class="mt-4 max-w-xl leading-relaxed text-white/75"
			>
				{movie.reason}
			</p>{/if}
	</article>
{/snippet}

<section
	class="bg-ink py-24 text-paper sm:py-36"
	aria-labelledby="weekly-title"
>
	<div class="page-container">
		<div
			class="grid gap-8 border-t border-white/30 pt-5 lg:grid-cols-12 lg:gap-6"
		>
			<p class="eyebrow text-white/65 lg:col-span-3">
				An independent selection<br />For your next watch
			</p>
			<div class="lg:col-span-9">
				<div class="flex flex-wrap items-end justify-between gap-6">
					<h2
						id="weekly-title"
						class="flex flex-wrap items-baseline gap-x-[0.2em] text-[clamp(3.5rem,8vw,8rem)] leading-none"
					>
						<span class="inline-block w-[2.54em] shrink-0"><Wordmark /></span>
						<span>weekly</span>
					</h2>
					{#if selection}<p class="eyebrow text-white/65">
							{issueDate(selection.week)}
						</p>{/if}
				</div>
				<div class="mt-8 flex flex-wrap items-end justify-between gap-6">
					<p class="max-w-md text-lg leading-relaxed text-white/75">
						Five films worth your time, picked each week.
					</p>
					<TextLink href={resolve('weekly')}>Read the latest issue</TextLink>
				</div>
			</div>
		</div>
		{#if movies.length > 0}
			<div class="mt-16 lg:ml-1/4">
				{@render filmCard(movies[0], true)}
				{#if movies.length > 1}
					<div class="mt-10 flex items-center justify-between gap-4">
						<p class="eyebrow text-white/65">More from this issue</p>
						{#if carousel}
							<div class="flex items-center gap-1">
								<button
									class="cursor-pointer border-0 bg-transparent p-3 text-paper hover:text-white/65 disabled:cursor-default disabled:text-white/25 focus-visible:outline-paper"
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
									class="cursor-pointer border-0 bg-transparent p-3 text-paper hover:text-white/65 disabled:cursor-default disabled:text-white/25 focus-visible:outline-paper"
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
						class={carousel ? 'mt-4 overflow-hidden' : 'mt-4 overflow-x-auto'}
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
							class="flex touch-pan-y touch-pinch-zoom gap-6 pb-4"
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
