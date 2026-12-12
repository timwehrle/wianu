<script lang="ts">
	import '../../styles/tailwind.css';
	import '../../styles/base.css';
	import { page } from '$app/state';
	import { resolve } from '$app/paths';
	import type { LayoutProps } from './$types';
	let { children, data }: LayoutProps = $props();
	const sections = [
		['Overview', '/admin'],
		['Weekly', '/admin/weekly'],
		['Identifiers', '/admin/identifiers']
	] as const;
</script>

<svelte:head
	><meta
		name="robots"
		content="noindex, nofollow"
	/></svelte:head
>
<div class="page-container max-w-7xl">
	<header
		class="flex flex-wrap items-center justify-between gap-6 border-b border-line py-6"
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
				{#each sections as [name, path] (path)}
					<a
						href={resolve(path)}
						aria-current={page.url.pathname === path ? 'page' : undefined}
						class="nav-link text-secondary aria-[current=page]:font-semibold aria-[current=page]:text-ink"
						>{name}</a
					>
				{/each}
			</nav>
			<form
				method="POST"
				action={resolve('/admin') + '?/logout'}
			>
				<button class="cursor-pointer hover:underline">Sign out</button>
			</form>
		{/if}
	</header>
	<main class="py-12">{@render children()}</main>
</div>
