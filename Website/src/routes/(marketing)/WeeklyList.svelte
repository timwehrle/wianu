<script lang="ts">
	import { resolve } from '$app/paths';
	import type { WeeklySelectionMovie } from '#lib/weekly/types.js';

	let { movies }: { movies: WeeklySelectionMovie[] } = $props();

	const year = (date: string) => date.slice(0, 4);
</script>

{#if movies.length > 0}
	<ol
		class="weekly-list"
		role="list"
	>
		{#each movies as movie, index (movie.id)}
			<li
				class="weekly-list-film"
				class:weekly-list-featured={index === 0}
			>
				<div
					class="weekly-list-art"
					class:poster-fallback={!movie.backdropPath && !!movie.posterPath}
				>
					{#if movie.backdropPath}
						<span class="film-grain">
							<img
								src={resolve('/(api)/images/tmdb/[size]/[file]', {
									size: index === 0 ? 'w1280' : 'w780',
									file: movie.backdropPath.slice(1)
								})}
								alt={`Still from ${movie.title}`}
								loading="lazy"
								width="1280"
								height="800"
							/>
						</span>
					{:else if movie.posterPath}
						<span class="film-grain">
							<img
								src={resolve('/(api)/images/tmdb/[size]/[file]', {
									size: 'w500',
									file: movie.posterPath.slice(1)
								})}
								alt={`Poster for ${movie.title}`}
								loading="lazy"
								width="500"
								height="750"
							/>
						</span>
					{:else}
						<div
							class="weekly-list-art-placeholder"
							aria-hidden="true"
						></div>
					{/if}
				</div>
				<div class="weekly-list-heading">
					<h3>
						<a
							class="weekly-list-film-link"
							href={resolve(`weekly#movie-${movie.id}`)}
						>
							{movie.title}
						</a>
					</h3>
					{#if movie.releaseDate}
						<p class="weekly-list-year">{year(movie.releaseDate)}</p>
					{/if}
				</div>
				{#if index === 0 && movie.reason}
					<div class="weekly-list-reason">
						<p class="weekly-list-reason-label">Why this one</p>
						<p class="weekly-list-reason-text">{movie.reason}</p>
					</div>
				{/if}
			</li>
		{/each}
	</ol>
{/if}

<style>
	.weekly-list {
		display: grid;
		grid-template-columns: repeat(2, minmax(0, 1fr));
		gap: calc(var(--spacing) * 8) var(--grid-gap);
		list-style: none;
	}

	.weekly-list-film {
		display: flex;
		flex-direction: column;
		gap: calc(var(--spacing) * 3);
		min-width: 0;
	}

	.weekly-list-art {
		aspect-ratio: 16/10;
		min-width: 0;
		overflow: hidden;
		background: var(--color-image-placeholder);
	}

	.weekly-list-art img,
	.weekly-list-art-placeholder {
		width: 100%;
		height: 100%;
		object-fit: cover;
	}

	.weekly-list-art.poster-fallback img {
		object-position: center 25%;
	}

	.weekly-list-heading {
		min-width: 0;
	}

	.weekly-list-heading h3 {
		font-size: var(--text-title);
	}

	.weekly-list-film-link {
		color: inherit;
		text-decoration: none;
	}

	.weekly-list-film-link:hover {
		text-decoration: underline;
		text-decoration-thickness: var(--border-width);
		text-underline-offset: 0.12em;
	}

	.weekly-list-year {
		margin-top: calc(var(--spacing) * 2);
		color: var(--color-secondary);
		font-size: var(--text-small);
	}

	.weekly-list-reason-label {
		margin-bottom: calc(var(--spacing) * 3);
		font-size: var(--text-small);
		font-weight: var(--weight-semibold);
	}

	.weekly-list-reason-text {
		max-width: var(--measure-editorial);
		font-family: var(--font-sans);
		font-size: var(--text-lead);
		line-height: var(--leading-copy);
	}

	.weekly-list-featured {
		grid-column: 1/-1;
		gap: calc(var(--spacing) * 5);
	}

	.weekly-list-featured .weekly-list-heading h3 {
		font-size: var(--text-heading);
	}

	@media (min-width: 768px) {
		.weekly-list-featured {
			display: grid;
			grid-template-columns: minmax(0, 1.4fr) minmax(0, 1fr);
			grid-template-rows: auto 1fr;
			gap: calc(var(--spacing) * 4) var(--space-fluid-md);
			align-items: start;
		}
		.weekly-list-featured .weekly-list-art {
			grid-column: 1;
			grid-row: 1/3;
		}
		.weekly-list-featured .weekly-list-heading,
		.weekly-list-featured .weekly-list-reason {
			grid-column: 2;
		}
	}
	@media (min-width: 992px) {
		.weekly-list {
			grid-template-columns: repeat(4, minmax(0, 1fr));
		}
	}
</style>
