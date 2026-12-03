<script lang="ts">
	import SiteNav from './SiteNav.svelte';
	import SiteFooter from './SiteFooter.svelte';
	import PrivacyPreferences from '#lib/components/PrivacyPreferences.svelte';

	let { children } = $props();
</script>

<div class="flex min-h-screen flex-col">
	<SiteNav />
	<main class="flex-1">
		{@render children()}
	</main>
	<SiteFooter />
	<PrivacyPreferences />
</div>
