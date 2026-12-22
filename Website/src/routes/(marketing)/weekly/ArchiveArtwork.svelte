<script lang="ts">
	import { onMount } from 'svelte';
	import { resolve } from '$app/paths';
	import type { WeeklyMovie } from '#lib/weekly/types.js';

	let {
		movieId,
		backdropPath
	}: { movieId: number | undefined; backdropPath?: string } = $props();

	let element: HTMLSpanElement;
	let image = $state<string | null>(null);

	let savedImage = $derived(
		backdropPath
			? resolve('/(api)/images/tmdb/[size]/[file]', {
					size: 'w500',
					file: backdropPath.slice(1)
				})
			: null
	);

	onMount(() => {
		if (!movieId || backdropPath) {
			return;
		}

		const controller = new AbortController();

		const observer = new IntersectionObserver(
			async (entries) => {
				if (!entries.some((entry) => entry.isIntersecting)) {
					return;
				}

				observer.disconnect();

				try {
					const response = await fetch(resolve(`v1/movie/${movieId}`), {
						signal: controller.signal
					});

					if (!response.ok) {
						return;
					}

					const movie: WeeklyMovie = await response.json();
					const path = movie.backdropPath ?? movie.posterPath;

					if (path) {
						image = resolve('/(api)/images/tmdb/[size]/[file]', {
							size: 'w500',
							file: path.slice(1)
						});
					}
				} catch {
					// Keep the quiet placeholder if artwork is unavailable.
				}
			},
			{ rootMargin: '200px' }
		);

		observer.observe(element);

		return () => {
			observer.disconnect();
			controller.abort();
		};
	});
</script>

<span
	class="block aspect-16/10 w-[clamp(4rem,9vw,7rem)] shrink-0 overflow-hidden bg-image-placeholder"
	bind:this={element}
	aria-hidden="true"
>
	{#if savedImage || image}
		<img
			class="block h-full w-full object-cover"
			src={savedImage || image || ''}
			alt=""
			loading="lazy"
		/>
	{/if}
</span>
