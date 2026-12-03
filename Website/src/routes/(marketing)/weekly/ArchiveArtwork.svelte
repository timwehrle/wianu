<script lang="ts">
	import { onMount } from 'svelte';
	import { resolve } from '$app/paths';
	import type { WeeklyMovie } from '#lib/weekly/types.js';

	let { movieId }: { movieId: number | undefined } = $props();
	let element: HTMLSpanElement;
	let image = $state<string | null>(null);

	onMount(() => {
		if (!movieId) {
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
							size: 'w780',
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
	{#if image}
		<img
			class="block h-full w-full object-cover"
			src={image}
			alt=""
			loading="lazy"
		/>
	{/if}
</span>
