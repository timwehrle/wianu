<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	let { message }: { message?: string } = $props();
</script>

<div class="max-w-(--measure-copy) border-t border-line pt-8">
	<h2 class="mb-block text-heading">Sign in</h2>
	<form
		class="grid gap-related"
		method="POST"
		action="?/login"
	>
		<label
			class="font-semibold"
			for="password">Password</label
		>
		<input
			class="admin-field w-full"
			id="password"
			type="password"
			name="password"
			autocomplete="current-password"
			required
		/>
		<Button
			class="mt-stack justify-self-start"
			type="submit">Sign in</Button
		>
	</form>
	{#if message}<p
			class="mt-stack text-ink"
			role="alert"
		>
			{message}
		</p>{/if}
</div>
