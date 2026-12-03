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

<article class={['border-t border-line pt-5', className]}>
	<div class="relative aspect-square overflow-hidden bg-panel">
		{@render image()}
	</div>
	<Eyebrow class="mt-8">{label}</Eyebrow>
	<h3 class="mt-5 text-3xl">{title}</h3>
	<p class="mt-4 max-w-sm leading-relaxed text-secondary">{description}</p>
</article>
