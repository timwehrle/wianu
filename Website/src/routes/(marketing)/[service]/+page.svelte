<script lang="ts">
	import ServiceLanding from './ServiceLanding.svelte';

	let { data } = $props();
</script>

<ServiceLanding
	service={data.service}
	movies={data.movies}
/>
