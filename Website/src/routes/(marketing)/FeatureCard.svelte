<script lang="ts">
	import type { Snippet } from 'svelte';
	import Eyebrow from '#lib/components/Eyebrow.svelte';

	let {
		image,
		label,
		title,
		description,
		class: className
	}: {
		image: Snippet;
		label: string;
		title: string;
		description: string;
		class?: string;
	} = $props();
</script>

<article class={className}>
	<div class="relative aspect-square overflow-hidden bg-panel">
		{@render image()}
	</div>
	<Eyebrow class="mt-block">{label}</Eyebrow>
	<h3 class="mt-related text-3xl">{title}</h3>
	<p class="mt-3 max-w-sm leading-relaxed text-secondary">{description}</p>
</article>
