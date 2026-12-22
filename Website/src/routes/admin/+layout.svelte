<script lang="ts">
	import '../../styles/tailwind.css';
	import '../../styles/base.css';
	import Button from '#lib/components/Button.svelte';
	import { page } from '$app/state';
	import { resolve } from '$app/paths';
	import type { LayoutProps } from './$types';
	import { sections } from './sections.js';

	let { children, data }: LayoutProps = $props();

	const navigation = [
		{ title: 'Overview', path: '/admin' } as const,
		...sections
	];
</script>

<svelte:head
	><meta
		name="robots"
		content="noindex, nofollow"
	/></svelte:head
>
<div class="page-container max-w-7xl">
	<header
		class="flex flex-wrap items-center justify-between gap-group border-b border-line py-6"
	>
		<a
			class="font-semibold no-underline"
			href={resolve('/admin')}>wianu / admin</a
		>
		{#if data.authenticated}
			<nav
				aria-label="Administration"
				class="flex flex-wrap gap-5"
			>
				{#each navigation as { title, path } (path)}
					<a
						href={resolve(path)}
						aria-current={page.url.pathname === path ? 'page' : undefined}
						class="nav-link text-secondary aria-[current=page]:font-semibold aria-[current=page]:text-ink"
						>{title}</a
					>
				{/each}
			</nav>
			<form
				method="POST"
				action={resolve('/admin') + '?/logout'}
			>
				<Button
					type="submit"
					variant="link">Sign out</Button
				>
			</form>
		{/if}
	</header>
	<main class="py-12">{@render children()}</main>
</div>
