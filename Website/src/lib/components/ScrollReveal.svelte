<script lang="ts">
	import type { Snippet } from 'svelte';

	let { children }: { children: Snippet } = $props();
</script>

<div class="scroll-reveal">
	{@render children()}
</div>

<style>
	@supports (animation-timeline: view()) and (animation-range: entry) {
		@media (prefers-reduced-motion: no-preference) {
			.scroll-reveal {
				animation: reveal linear both;
				animation-timeline: view();
				animation-range: entry 0% entry 45%;
			}
		}
	}

	@keyframes reveal {
		from {
			opacity: 0.8;
			transform: translateY(64px);
		}
		to {
			opacity: 1;
			transform: translateY(0);
		}
	}
</style>
