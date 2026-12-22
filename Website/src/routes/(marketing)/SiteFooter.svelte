<script lang="ts">
	import { resolve } from '$app/paths';
	import { onMount } from 'svelte';
	import { openPrivacySettings } from '#lib/privacy/analytics.js';
	import { services } from '#lib/services.js';
	import Wordmark from '#lib/components/Wordmark.svelte';

	const year = new Date().getFullYear();
	let interactive = $state(false);

	onMount(() => {
		interactive = true;
	});
</script>

<footer class="page-container">
	<div class="flex flex-col items-start gap-group py-10">
		<nav
			class="flex flex-wrap gap-x-8 gap-y-4 text-xl"
			aria-label="Footer navigation"
		>
			<a
				class="nav-link"
				href={resolve('weekly')}>Weekly</a
			>
			<a
				class="nav-link"
				href="https://github.com/timwehrle/Wianu/releases"
				target="_blank"
				rel="noopener noreferrer">Changelog</a
			>
			<a
				class="nav-link"
				href="https://ko-fi.com/timwehrle"
				target="_blank"
				rel="noopener noreferrer">Support</a
			>
			{#each services as service (service.slug)}
				<a
					class="nav-link"
					href={resolve('/(marketing)/[service]', { service: service.slug })}
					>{service.name} on Mac</a
				>
			{/each}
		</nav>
	</div>
	<div
		class="flex flex-wrap justify-between gap-stack border-t border-line pt-5 text-sm text-secondary"
	>
		<p>© {year} Wianu</p>
		<nav
			class="flex flex-wrap gap-x-6 gap-y-3"
			aria-label="Legal navigation"
		>
			<a
				class="nav-link"
				href={resolve('privacy-policy')}>Privacy policy</a
			>
			<a
				class="nav-link"
				href={resolve('imprint')}>Imprint</a
			>
			{#if interactive}<button
					class="nav-link cursor-pointer border-0 bg-transparent text-inherit"
					id="privacy-settings-trigger"
					onclick={openPrivacySettings}>Privacy settings</button
				>{:else}<a
					class="nav-link"
					href={resolve('privacy-policy#analytics-settings')}
					>Privacy settings</a
				>{/if}
		</nav>
	</div>
	<div class="mt-12 aspect-[81.413/19] overflow-hidden sm:mt-20">
		<a
			class="block w-full text-ink focus-visible:-outline-offset-2"
			aria-label="Wianu home"
			href={resolve('')}><Wordmark /></a
		>
	</div>
</footer>
