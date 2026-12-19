<script lang="ts">
	import {
		BookmarkIcon,
		CheckIcon,
		ChevronLeftIcon,
		ChevronRightIcon,
		FilmIcon,
		GlobeIcon,
		HouseIcon
	} from '@lucide/svelte';
	import { services, type StreamingService } from '#lib/services.js';
	import Eyebrow from '#lib/components/Eyebrow.svelte';
	import type { WeeklySelectionMovie } from '#lib/weekly/types.js';
	import { resolve } from '$app/paths';

	let {
		service,
		picks
	}: { service: StreamingService; picks: WeeklySelectionMovie[] } = $props();

	let index = $state(0);
	let pick = $derived(picks[index]);
	let saved = $state<WeeklySelectionMovie[]>([]);
	let isSaved = $derived(saved.some((item) => item.id === pick?.id));
</script>

<figure class="min-w-0 lg:col-span-2">
	<div
		class={[
			'window grid overflow-clip rounded-2xl bg-[#1d1d1d] text-sm text-white shadow-xl',
			pick && 'md:grid-cols-[15rem_1fr] lg:grid-cols-[17rem_1fr]'
		]}
	>
		<div class="bg-[#282727] p-3 md:p-4">
			<div
				class="mb-5 hidden items-center gap-2 pl-2 md:flex"
				aria-hidden="true"
			>
				{#each ['#ff605c', '#ffbd44', '#00ca4e'] as color (color)}
					<span
						class="size-3 rounded-full"
						style:background={color}
					></span>
				{/each}
			</div>
			<div
				class="mb-5 hidden items-center gap-3 rounded-lg bg-[#df7265] px-3 py-2 font-semibold md:flex"
			>
				<HouseIcon
					size={18}
					aria-hidden="true"
				/> Home
			</div>
			<p class="mb-1 px-2 text-xs font-semibold text-white/65">
				Continue Watching
			</p>
			<div class={!pick ? 'sm:grid sm:grid-cols-2 lg:grid-cols-4' : ''}>
				{#each services as site (site.slug)}
					<details
						class="group"
						open={site.slug === service.slug}
					>
						<summary
							class="flex min-h-11 cursor-pointer list-none items-center gap-2 rounded-lg px-2 font-medium hover:bg-white/10 focus-visible:outline-white [&::-webkit-details-marker]:hidden"
						>
							<ChevronRightIcon
								size={15}
								aria-hidden="true"
								class="text-white/60 transition-transform group-open:rotate-90 motion-reduce:transition-none"
							/>
							<GlobeIcon
								size={18}
								strokeWidth={1.6}
								class="text-white/75"
								aria-hidden="true"
							/>
							{site.name}
							<span class="ml-auto text-xs text-white/60 group-open:hidden"
								>{site.demo.queue.length}</span
							>
						</summary>
						<ul class="space-y-3 pr-2 pb-3 pl-8">
							{#each site.demo.queue as entry (entry.title)}
								<li>
									{entry.title}
									{#if entry.episode}<p class="text-xs text-white/65">
											{entry.episode}
										</p>{/if}
									<progress
										class="mt-1 block h-1.5 w-full overflow-clip rounded-full"
										aria-label={entry.title}
										value={entry.progress}
										max="100"
									></progress>
								</li>
							{/each}
						</ul>
					</details>
				{/each}
			</div>
			{#if saved.length}
				<p class="mt-4 mb-2 px-2 text-xs font-semibold text-white/65">
					Watchlist
				</p>
				{#each saved as movie (movie.id)}
					<p class="flex items-center gap-2 px-2 py-1">
						<FilmIcon
							size={16}
							aria-hidden="true"
						/>{movie.title}
					</p>
				{/each}
			{/if}
		</div>
		{#if pick}
			<div class="row-start-1 min-w-0 md:col-start-2">
				<div
					class="feature relative isolate flex min-h-80 flex-col justify-between p-5 sm:p-8 lg:min-h-96"
				>
					{#if pick.backdropPath}
						<img
							class="absolute inset-0 -z-20 size-full object-cover"
							alt=""
							fetchpriority="high"
							src={resolve('/(api)/images/tmdb/[size]/[file]', {
								size: 'w1280',
								file: pick.backdropPath.slice(1)
							})}
						/>
					{/if}
					<div class="flex items-center justify-between">
						<span class="text-lg font-semibold">Home</span>
						<div class="flex items-center gap-3 text-xs tabular-nums">
							<button
								aria-label="Previous pick"
								onclick={() =>
									(index = (index + picks.length - 1) % picks.length)}
								><ChevronLeftIcon size={18} /></button
							>
							{index + 1} / {picks.length}
							<button
								aria-label="Next pick"
								onclick={() => (index = (index + 1) % picks.length)}
								><ChevronRightIcon size={18} /></button
							>
						</div>
					</div>
					<div class="mt-12 max-w-sm">
						<div
							aria-live="polite"
							aria-atomic="true"
						>
							<p class="text-3xl leading-tight font-bold lg:text-5xl">
								{pick.title}
							</p>
							<p class="mt-2 text-white/75">
								{pick.releaseDate.slice(0, 4)} · Movie
							</p>
							<p class="my-4 line-clamp-3">{pick.overview}</p>
						</div>
						<button
							class="gap-2 px-4 font-medium"
							disabled={isSaved}
							onclick={() => (saved = [pick, ...saved])}
						>
							{#if isSaved}<CheckIcon size={16} /> In Watchlist{:else}<BookmarkIcon
									size={16}
								/> Add to Watchlist{/if}
						</button>
					</div>
				</div>
				<div class="px-5 pt-2 pb-6 sm:px-8">
					<p class="mb-4 text-xl font-bold">Wianu Weekly</p>
					<ol class="flex gap-4 overflow-x-auto pb-2">
						{#each picks as movie, i (movie.id)}
							<li
								class="flex w-36 shrink-0 items-end xl:w-[calc((100%-4rem)/5)]"
							>
								<span
									aria-hidden="true"
									class="text-4xl leading-none font-bold text-white/35 lg:text-6xl"
									>{i + 1}</span
								>
								<a
									href={resolve(`weekly#movie-${movie.id}`)}
									class="block aspect-[2/3] w-full min-w-0 max-w-36 overflow-clip rounded-lg bg-white/10 focus-visible:outline-white focus-visible:-outline-offset-2"
								>
									{#if movie.posterPath}
										<img
											class="size-full object-cover"
											src={resolve('/(api)/images/tmdb/[size]/[file]', {
												size: 'w500',
												file: movie.posterPath.slice(1)
											})}
											loading="lazy"
											alt={movie.title}
										/>
									{:else}<span class="block p-2">{movie.title}</span>{/if}
								</a>
							</li>
						{/each}
					</ol>
				</div>
			</div>
		{/if}
	</div>
	<Eyebrow
		as="figcaption"
		class="mt-4 text-secondary"
		>Interactive preview · Sample viewing history{#if pick}
			· Film data and images by TMDB · Watchlist changes stay in this demo{/if}</Eyebrow
	>
</figure>

<style>
	.window {
		font-family: system-ui, sans-serif;
	}
	button {
		display: inline-flex;
		align-items: center;
		justify-content: center;
		min-height: 44px;
		min-width: 44px;
		border-radius: 999px;
		background: #141414aa;
		box-shadow: inset 0 0 0 1px #ffffff42;
		cursor: pointer;
	}
	button:hover:enabled {
		background: #454545;
	}
	button:focus-visible {
		outline-color: white;
	}
	button:disabled {
		cursor: default;
	}
	progress {
		appearance: none;
		background: #444;
		color: #e47969;
	}
	progress::-webkit-progress-bar {
		background: #444;
	}
	progress::-webkit-progress-value {
		background: #e47969;
		border-radius: 1rem;
	}
	progress::-moz-progress-bar {
		background: #e47969;
		border-radius: 1rem;
	}
	.feature::before {
		content: '';
		position: absolute;
		inset: 0;
		z-index: -1;
		background:
			linear-gradient(0deg, #1d1d1d, transparent 65%),
			linear-gradient(90deg, #090909eb, transparent 95%);
	}
	@media (width < 48rem) {
		.feature::before {
			background: linear-gradient(0deg, #1d1d1d, #141414c9 52%, #14141444);
		}
	}
</style>
