<script lang="ts">
	import type { Snippet } from 'svelte';

	let {
		children,
		as = 'p',
		class: className
	}: {
		children: Snippet;
		as?: 'p' | 'span' | 'figcaption';
		class?: string;
	} = $props();
</script>

<svelte:element
	this={as}
	class={['font-mono text-xs leading-normal uppercase', className]}
>
	{@render children()}
</svelte:element>
