<script lang="ts">
	import '../../styles/tailwind.css';
	import '../../styles/base.css';
	import SiteLayout from './SiteLayout.svelte';

	let { children } = $props();
</script>

<SiteLayout>
	{@render children()}
</SiteLayout>
