<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	import { SearchIcon } from '@lucide/svelte';

	let {
		label,
		value = '',
		searching = false
	}: { label: string; value?: string; searching?: boolean } = $props();

	const id = $props.id();
</script>

<label
	for={id}
	class="mb-related block font-semibold">{label}</label
>
<div class="flex flex-wrap gap-related">
	<input
		{id}
		name="q"
		{value}
		required
		maxlength="200"
		placeholder="Search by title"
		class="admin-field flex-[1_1_12rem]"
	/>
	<Button
		type="submit"
		disabled={searching}
	>
		<SearchIcon
			size="var(--icon-size)"
			strokeWidth={1.5}
			aria-hidden="true"
		/>
		{searching ? 'Searching…' : 'Search TMDB'}
	</Button>
</div>
