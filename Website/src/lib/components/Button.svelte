<script lang="ts">
	import type { Snippet } from 'svelte';
	import type {
		HTMLAnchorAttributes,
		HTMLButtonAttributes
	} from 'svelte/elements';

	type Props = {
		children: Snippet;
		size?: 'default' | 'icon';
		variant?: keyof typeof variants;
	} & (
		| (HTMLButtonAttributes & { href?: never; element?: HTMLButtonElement })
		| (HTMLAnchorAttributes & {
				href: string;
				element?: HTMLAnchorElement;
				type?: never;
		  })
	);

	let {
		children,
		element = $bindable<HTMLButtonElement | HTMLAnchorElement>(),
		href,
		class: className,
		type = 'button',
		size = 'default',
		variant = 'primary',
		...attributes
	}: Props = $props();

	const variants = {
		primary: 'bg-ink text-paper hover:bg-secondary',
		light: 'bg-white text-ink hover:bg-panel',
		link: 'hover:underline underline-offset-4',
		glass: 'border border-line bg-panel text-ink hover:bg-line'
	};

	const classes = $derived([
		'button inline-flex max-w-full shrink-0 cursor-pointer items-center justify-center gap-related text-center no-underline disabled:cursor-not-allowed disabled:opacity-45',
		`button-${size}`,
		`button-${variant}`,
		variant !== 'link' &&
			(size === 'icon' ? 'h-11 w-11 p-0' : 'min-h-11 px-6 py-4 text-sm'),
		variants[variant],
		className
	]);
</script>

{#if href !== undefined}
	<a
		bind:this={element}
		{...attributes as HTMLAnchorAttributes}
		{href}
		class={classes}
	>
		{@render children()}
	</a>
{:else}
	<button
		bind:this={element}
		{...attributes as HTMLButtonAttributes}
		{type}
		class={classes}
	>
		{@render children()}
	</button>
{/if}
