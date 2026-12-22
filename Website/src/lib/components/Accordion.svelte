<script lang="ts">
	import { ChevronDownIcon } from '@lucide/svelte';
	import type { Snippet } from 'svelte';

	let { title, children }: { title: string; children: Snippet } = $props();
</script>

<details class="group border-b border-line">
	<summary
		class="flex cursor-pointer list-none items-center justify-between gap-group py-5 text-xl [&::-webkit-details-marker]:hidden"
	>
		{title}
		<ChevronDownIcon
			class="shrink-0 transition-transform duration-300 ease-in-out group-open:rotate-180 motion-reduce:transition-none"
			size={22}
			strokeWidth={1.5}
			aria-hidden="true"
		/>
	</summary>
	<div class="min-h-0 overflow-clip">
		<div class="pb-6">
			{@render children()}
		</div>
	</div>
</details>

<style>
	@media (prefers-reduced-motion: no-preference) {
		/* Keep the content visible until the closing transition finishes. */
		details::details-content {
			display: grid;
			grid-template-rows: 0fr;
			opacity: 0;
			transition:
				grid-template-rows 300ms ease-in-out,
				opacity 300ms ease-in-out,
				content-visibility 300ms allow-discrete;
		}

		details[open]::details-content {
			grid-template-rows: 1fr;
			opacity: 1;
		}
	}
</style>
