<script lang="ts">
	import type { Snippet } from 'svelte';
	import type {
		HTMLAnchorAttributes,
		HTMLButtonAttributes
	} from 'svelte/elements';

	type Props = {
		children: Snippet;
		size?: 'default' | 'icon';
		variant?: 'glass' | 'link' | 'primary' | 'light';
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
</script>

{#if href !== undefined}
	<a
		bind:this={element}
		{...attributes as HTMLAnchorAttributes}
		{href}
		class={[
			'button inline-flex max-w-full shrink-0 cursor-pointer items-center justify-center gap-2 border-0 text-center no-underline disabled:cursor-not-allowed disabled:opacity-45',
			`button-${size}`,
			`button-${variant}`,
			size === 'icon' ? 'h-11 w-11 p-0' : 'min-h-11 px-6 py-4 text-sm',
			variant === 'primary'
				? 'bg-ink text-paper hover:bg-secondary'
				: variant === 'light'
					? 'bg-white text-ink hover:bg-panel'
					: variant === 'link'
						? 'min-h-0 p-0 underline underline-offset-4'
						: 'border border-line bg-panel text-ink hover:bg-line',
			className
		]}
	>
		{@render children()}
	</a>
{:else}
	<button
		bind:this={element}
		{...attributes as HTMLButtonAttributes}
		{type}
		class={[
			'button inline-flex max-w-full shrink-0 cursor-pointer items-center justify-center gap-2 border-0 text-center no-underline disabled:cursor-not-allowed disabled:opacity-45',
			`button-${size}`,
			`button-${variant}`,
			size === 'icon' ? 'h-11 w-11 p-0' : 'min-h-11 px-6 py-4 text-sm',
			variant === 'primary'
				? 'bg-ink text-paper hover:bg-secondary'
				: variant === 'light'
					? 'bg-white text-ink hover:bg-panel'
					: variant === 'link'
						? 'min-h-0 p-0 underline underline-offset-4'
						: 'border border-line bg-panel text-ink hover:bg-line',
			className
		]}
	>
		{@render children()}
	</button>
{/if}
