<script lang="ts">
	import { resolve } from '$app/paths';
	import Button from '#lib/components/Button.svelte';

	let { light = false }: { light?: boolean } = $props();
</script>

<Button
	variant={light ? 'light' : 'primary'}
	href={resolve('download')}
	data-sveltekit-reload
	target="_blank"
	rel="noopener noreferrer">Download for macOS 26+</Button
>
