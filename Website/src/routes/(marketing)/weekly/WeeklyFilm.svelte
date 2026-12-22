<script lang="ts">
	import { resolve } from '$app/paths';
	import { ArrowUpRightIcon } from '@lucide/svelte';
	import type { WeeklySelectionMovie } from '#lib/weekly/types.js';
	import { year } from './utils';

	let { movie, index }: { movie: WeeklySelectionMovie; index: number } =
		$props();

	const numberLayouts = [
		'relative col-span-full row-start-1 leading-none',
		'absolute top-16 right-0 md:top-8',
		'absolute top-[0.25em] left-0',
		'absolute top-12 left-0',
		'absolute top-12 right-0'
	];

	const artLayouts = [
		'col-[2/7] row-start-2 md:col-[2/13]',
		'col-[1/5] row-start-2 md:col-[1/6] md:row-[1/4] md:mt-block',
		'col-[3/7] row-start-1 pt-[round(nearest,26vw,var(--spacing))] md:col-[3/9] md:row-[1/4] md:pt-[round(nearest,min(19vw,10rem),var(--spacing))]',
		'col-[1/6] row-start-2 md:col-[1/10]',
		'col-[1/5] row-start-1 md:col-[2/7]'
	];

	const headingLayouts = [
		'col-[1/7] row-start-3 min-[576px]:flex min-[576px]:items-baseline min-[576px]:justify-between min-[576px]:gap-block md:col-[2/12]',
		'col-[2/7] row-start-3 md:col-[7/13] md:row-start-2',
		'col-[1/7] row-start-2 md:col-[9/13]',
		'col-[3/7] row-start-1 text-right md:col-[5/13]',
		'col-[1/6] row-start-2 md:col-[2/7]'
	];

	const bodyLayouts = [
		'col-[2/7] row-start-4 md:col-[6/12]',
		'col-[2/7] row-start-4 md:col-[7/12] md:row-start-3',
		'col-[2/7] row-start-3 md:col-[9/13]',
		'col-[2/7] row-start-3 md:col-[8/13]',
		'col-[2/7] row-start-3 md:col-[8/13] md:row-start-2'
	];
</script>

<li
	id={`movie-${movie.id}`}
	class={`relative grid scroll-mt-28 grid-cols-6 gap-x-(--grid-gap) gap-y-(--space-fluid-sm) border-t border-ink py-20 md:grid-cols-12 md:py-(--space-fluid-xl) ${index === 0 ? 'pt-(--space-fluid-md) md:pt-(--space-fluid-md)' : ''}`}
>
	<span
		class={`pointer-events-none z-0 font-sans text-number font-normal text-muted ${numberLayouts[index] ?? 'absolute top-16 left-0 md:top-(--space-fluid-lg)'} ${index === 0 ? '' : 'leading-display'}`}
		aria-hidden="true">{String(index + 1).padStart(2, '0')}</span
	>
	<div
		class={`relative z-1 min-w-0 self-start ${index === 0 ? '-mt-[round(nearest,calc(var(--text-number)*0.33+var(--space-fluid-sm)),var(--spacing))]' : ''} ${!movie.backdropPath && index === 0 ? 'col-[2/6] row-start-2 md:col-[3/9]' : !movie.backdropPath && index === 3 ? 'col-[2/6] row-start-2 md:col-[4/9]' : (artLayouts[index] ?? '')}`}
	>
		{#if movie.backdropPath || movie.posterPath}
			<img
				src={resolve('/(api)/images/tmdb/[size]/[file]', {
					size: movie.backdropPath ? 'w1280' : 'w780',
					file: (movie.backdropPath || movie.posterPath || '').slice(1)
				})}
				alt={`${movie.backdropPath ? 'Still from' : 'Poster for'} ${movie.title}`}
				loading={index === 0 ? 'eager' : 'lazy'}
				class={`block w-full bg-image-placeholder object-cover ${!movie.backdropPath ? 'aspect-2/3' : index === 1 ? 'aspect-4/5 object-[62%_center]' : index === 3 ? 'aspect-21/8 object-[center_45%]' : 'aspect-16/10'} ${index === 2 ? 'object-[center_42%]' : ''}`}
			/>
		{:else}
			<div
				class="aspect-2/3 w-full bg-image-placeholder"
				aria-hidden="true"
			></div>
		{/if}
		<a
			class="absolute right-5 bottom-5 hidden items-center gap-related bg-ink/75 px-3 py-2 text-sm text-paper no-underline hover:bg-ink focus-visible:outline-(length:--focus-width) focus-visible:outline-offset-(--focus-offset) focus-visible:outline-paper md:inline-flex"
			href={`wianu://movie/${movie.id}`}
			aria-label={`Open ${movie.title} in Wianu`}
			>Open in Wianu <ArrowUpRightIcon
				size={20}
				strokeWidth={1.5}
				aria-hidden="true"
			/></a
		>
	</div>
	<div class={`relative z-1 min-w-0 ${headingLayouts[index] ?? ''}`}>
		<h3
			class={`wrap-anywhere ${index === 4 ? 'text-heading-large' : 'text-heading-display'}`}
		>
			{movie.title}
		</h3>
		{#if movie.releaseDate}<p
				class={`font-sans text-editorial-meta/heading text-secondary ${index === 0 ? 'mt-related text-right min-[576px]:mt-0 min-[576px]:text-left' : ''}`}
			>
				{year(movie.releaseDate)}
			</p>{/if}
	</div>
	<div class={`relative z-1 min-w-0 ${bodyLayouts[index] ?? ''}`}>
		{#if movie.reason}
			<div>
				<p class="mb-3 text-body font-semibold">Why this one</p>
				<p class="font-sans text-editorial/copy">
					{movie.reason}
				</p>
			</div>
		{/if}
		{#if movie.overview}<p
				class="mt-5 max-w-[58ch] text-body/reading text-secondary"
			>
				{movie.overview}
			</p>{/if}
	</div>
</li>
