<script lang="ts">
	import { resolve } from '$app/paths';
	import Wordmark from '#lib/components/Wordmark.svelte';

	let hidden = $state(false);
	let lastScrollY = 0;

	function handleScroll() {
		const currentScrollY = Math.max(0, window.scrollY);

		if (currentScrollY < 80) {
			hidden = false;
			lastScrollY = currentScrollY;
		} else if (Math.abs(currentScrollY - lastScrollY) >= 8) {
			hidden = currentScrollY > lastScrollY;
			lastScrollY = currentScrollY;
		}
	}
</script>

<svelte:window onscroll={handleScroll} />

<div
	class="h-20 [body:has(.hero-backdrop)_&]:hidden"
	aria-hidden="true"
></div>
<header
	class="fixed top-0 z-30 w-full text-white mix-blend-difference [body:has(.hero-backdrop)_&]:top-1 sm:[body:has(.hero-backdrop)_&]:top-3"
>
	<nav
		class="page-container flex min-h-20 max-w-none items-center justify-between gap-group sm:[body:has(.hero-backdrop)_&]:w-[calc(100%-24px)]"
		aria-label="Site navigation"
	>
		<a
			class="block w-[5.1rem] text-inherit"
			aria-label="Wianu home"
			href={resolve('')}><Wordmark /></a
		>
		<div
			class={[
				'flex items-center gap-5 text-base sm:gap-10',
				'transition-[translate,opacity] duration-500 ease-in-out motion-reduce:transition-none',
				'focus-within:pointer-events-auto focus-within:translate-y-0 focus-within:opacity-100',
				hidden
					? 'pointer-events-none -translate-y-20 opacity-0'
					: 'translate-y-0 opacity-100'
			]}
		>
			<a
				class="nav-link hidden sm:inline"
				href={`${resolve('')}#the-app`}>The app</a
			>
			<a
				class="nav-link"
				href={resolve('weekly')}
				data-sveltekit-reload>weekly</a
			>
			<a
				class="nav-link"
				href={resolve('download')}
				data-sveltekit-reload
				target="_blank"
				rel="noopener noreferrer">Download</a
			>
		</div>
	</nav>
</header>
