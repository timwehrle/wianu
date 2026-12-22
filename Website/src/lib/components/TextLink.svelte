<script lang="ts">
	import { ArrowRightIcon, ArrowUpRightIcon } from '@lucide/svelte';
	import type { Snippet } from 'svelte';
	import type { HTMLAnchorAttributes } from 'svelte/elements';

	let {
		children,
		inline = false,
		class: className,
		...attributes
	}: HTMLAnchorAttributes & { children: Snippet; inline?: boolean } = $props();

	const Arrow = $derived(
		attributes.target === '_blank' ? ArrowUpRightIcon : ArrowRightIcon
	);
</script>

<a
	{...attributes}
	class={[
		inline
			? 'underline'
			: 'inline-flex items-center gap-3 border-b border-current pb-1 text-sm leading-copy text-inherit no-underline hover:opacity-70 focus-visible:outline-current',
		className
	]}
>
	<span>{@render children()}</span>
	<Arrow
		class={inline ? 'inline-block align-middle' : undefined}
		size={inline ? '1em' : 16}
		strokeWidth={1.5}
		aria-hidden="true"
	/>
</a>
