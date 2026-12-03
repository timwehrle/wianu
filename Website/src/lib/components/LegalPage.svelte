<script lang="ts">
	import type { Snippet } from 'svelte';
	let { title, children }: { title: string; children: Snippet } = $props();
</script>

<div class="page-container pt-16 pb-(--space-fluid-lg)">
	<article>
		<header class="py-(--space-fluid-md)">
			<h1 class="text-display">{title}</h1>
		</header>
		<div
			class="max-w-(--measure-prose) pt-8 text-lg leading-reading [&_section+section]:mt-12 [&_h2]:mb-5 [&_h2]:text-title [&_p+p]:mt-4 [&_ul]:mt-4 [&_ul]:mb-4 [&_ul]:list-disc [&_ul]:pl-6 [&_address]:not-italic [&_a]:underline [&_a]:underline-offset-[0.2em]"
		>
			{@render children()}
		</div>
	</article>
</div>
