<script lang="ts">
	import { ArrowRightIcon, ArrowUpRightIcon } from '@lucide/svelte';
	import type { Snippet } from 'svelte';
	import type { HTMLAnchorAttributes } from 'svelte/elements';

	let {
		children,
		class: className,
		...attributes
	}: HTMLAnchorAttributes & { children: Snippet } = $props();
</script>

<a
	{...attributes}
	class={`inline-flex items-center gap-3 border-b border-current pb-1 text-sm leading-copy text-inherit no-underline hover:opacity-70 focus-visible:outline-current${className ? ` ${className}` : ''}`}
>
	<span>{@render children()}</span>
	{#if attributes.target === '_blank'}
		<ArrowUpRightIcon
			size={16}
			strokeWidth={1.5}
			aria-hidden="true"
		/>
	{:else}
		<ArrowRightIcon
			size={16}
			strokeWidth={1.5}
			aria-hidden="true"
		/>
	{/if}
</a>
