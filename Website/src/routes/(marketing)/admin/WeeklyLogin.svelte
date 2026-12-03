<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	let { message }: { message?: string } = $props();
</script>

<div class="max-w-(--measure-copy) border-t border-line pt-8">
	<h2 class="mb-8 text-heading">Sign in</h2>
	<form
		class="grid gap-3"
		method="POST"
		action="?/login"
	>
		<label
			class="font-semibold"
			for="password">Password</label
		>
		<input
			class="min-h-(--control-size) rounded-none border border-line bg-paper px-5 py-3 text-ink focus-visible:outline-offset-0 w-full"
			id="password"
			type="password"
			name="password"
			autocomplete="current-password"
			required
		/>
		<Button
			class="mt-2 justify-self-start"
			type="submit">Sign in</Button
		>
	</form>
	{#if message}<p
			class="mt-4 text-ink"
			role="alert"
		>
			{message}
		</p>{/if}
</div>
