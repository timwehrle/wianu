<script lang="ts">
	import { resolve } from '$app/paths';
	import Button from '#lib/components/Button.svelte';
	import watchlistImage from '#lib/assets/app-watchlist.png';
	import watchingImage from '#lib/assets/app-continue-watching.png';
</script>

<section class="home-hero">
	<div class="home-hero-copy page-container">
		<h1 class="home-hero-title">
			All your streaming. <br /><em>One home.</em>
		</h1>
		<p>
			Your streaming services, watchlist and a curated selection of films.
			Together in one native Mac app.
		</p>
		<div class="hero-actions">
			<div class="hero-download">
				<Button
					variant="primary"
					href={resolve('download')}
					data-sveltekit-reload
					target="_blank"
					rel="noopener noreferrer">Download for macOS 26+</Button
				>
			</div>
			<a
				class="hero-app-link"
				href={resolve('the-app')}>Explore the app</a
			>
		</div>
	</div>
	<div class="home-hero-stage page-container">
		<div class="app-showcase">
			<div class="app-window">
				<enhanced:img
					class="home-hero-image"
					src="#lib/assets/wianu-app.png"
					alt="Wianu showing streaming services, Continue Watching and a watchlist beside Apple TV"
					fetchpriority="high"
				/>
			</div>
			<div
				class="watching-detail"
				aria-hidden="true"
			>
				<img
					src={watchingImage}
					alt=""
					width="458"
					height="214"
				/>
			</div>
			<div
				class="watchlist-detail"
				aria-hidden="true"
			>
				<img
					src={watchlistImage}
					alt=""
					width="454"
					height="596"
				/>
			</div>
		</div>
	</div>
</section>

<style lang="scss">
	.home-hero {
		overflow: hidden;
		padding-block: calc(var(--page-top) + var(--space-6)) var(--space-fluid-lg);
		background: linear-gradient(165deg, #461519 0%, #8b2723 44%, #d65b45 100%);
		color: #fff;
	}

	.home-hero-copy {
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: var(--space-6);
		padding-bottom: var(--space-fluid-lg);
		text-align: center;

		p {
			max-width: var(--measure-copy);
			font-size: var(--text-lead);
		}
	}

	.home-hero-title {
		font-family: var(--font-sans);
		font-size: clamp(3rem, 6.5vw, 7rem);
		font-weight: var(--weight-semibold);
		line-height: 1;

		em {
			font-family: var(--font-serif);
			font-weight: var(--weight-regular);
		}
	}

	.hero-actions {
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		justify-content: center;
		gap: var(--space-5) var(--space-6);
	}

	.hero-download {
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: var(--space-3);

		span {
			color: #fff;
			font-size: var(--text-small);
		}
	}

	.hero-app-link {
		color: #fff;
		text-decoration: underline;
		text-underline-offset: 0.25em;

		&:hover {
			text-decoration-thickness: 2px;
		}
	}

	.home-hero-stage {
		max-width: 82rem;
	}

	.app-showcase {
		position: relative;
		padding: clamp(var(--space-3), 2vw, var(--space-6));
		border: 1px solid rgb(255 255 255 / 25%);
		border-radius: clamp(1rem, 2vw, 1.75rem);
		background: linear-gradient(
			135deg,
			rgb(255 255 255 / 18%),
			rgb(255 255 255 / 4%)
		);
		box-shadow:
			0 30px 80px rgb(35 9 8 / 20%),
			inset 0 1px rgb(255 255 255 / 25%);
	}

	.app-window {
		overflow: hidden;
		border-radius: var(--space-3);
		box-shadow: 0 20px 50px rgb(35 9 8 / 35%);
	}

	.home-hero-image {
		width: 100%;
		min-width: 37.5rem;
		height: auto;

		@include at-least(medium) {
			min-width: 0;
		}
	}

	.watching-detail {
		display: none;

		@include at-least(large) {
			display: block;
			position: absolute;
			left: -1rem;
			bottom: 3rem;
			width: clamp(12rem, 19vw, 17rem);
			overflow: hidden;
			border: 1px solid rgb(255 255 255 / 25%);
			border-radius: var(--space-3);
			box-shadow: 0 18px 45px rgb(35 9 8 / 35%);
		}

		img {
			width: 100%;
			height: auto;
		}
	}

	.watchlist-detail {
		display: none;

		@include at-least(large) {
			display: block;
			position: absolute;
			right: clamp(-1rem, -1vw, 0rem);
			bottom: -2rem;
			width: clamp(9rem, 15vw, 13rem);
			max-height: 16rem;
			overflow: hidden;
			border: 1px solid rgb(255 255 255 / 25%);
			border-radius: var(--space-3);
			box-shadow: 0 18px 45px rgb(35 9 8 / 35%);
		}

		img {
			width: 100%;
			height: auto;
		}
	}
</style>
