<script lang="ts">
	import { resolve } from '$app/paths';
	import Button from '#lib/components/Button.svelte';

	let {
		idPrefix = 'weekly',
		id,
		title,
		value,
		onchange
	}: {
		idPrefix?: string;
		id: number;
		title: string;
		value: string | null;
		onchange: (path: string | null) => void;
	} = $props();

	let images = $state<string[] | null>(null);
	let loading = $state(false);
	let error = $state('');
	let open = $state(false);

	async function loadImages() {
		if (open) {
			open = false;

			return;
		}

		open = true;

		if (images) {
			return;
		}

		loading = true;
		error = '';

		try {
			const response = await fetch(
				resolve('/admin/weekly/images/[id]', { id: String(id) })
			);

			if (!response.ok) {
				throw new Error('Could not load images. Please try again.');
			}

			const data = await response.json();

			images = data.backdrops;
		} catch {
			open = false;
			error = 'Could not load images. Please try again.';
		} finally {
			loading = false;
		}
	}
</script>

<div class="mt-group ml-15 grid min-w-0 gap-related">
	<input
		type="hidden"
		name="backdrop"
		value={value ?? ''}
	/>
	<p class="font-semibold">Image</p>
	<div class="flex flex-wrap items-center gap-stack">
		{#if value}
			<img
				class="aspect-video w-[min(100%,16rem)] object-cover"
				src={resolve('/(api)/images/tmdb/[size]/[file]', {
					size: 'w500',
					file: value.slice(1)
				})}
				alt={`Selected image for ${title}`}
			/>
		{:else}
			<div
				class="grid aspect-video w-[min(100%,16rem)] place-items-center bg-surface p-4 text-center text-secondary"
			>
				No image selected
			</div>
		{/if}
		<div
			class="grid justify-items-start gap-3 [&_p]:text-small [&_p]:text-secondary"
		>
			<p>
				{value ? 'Selected image' : 'The poster will be used if available.'}
			</p>
			<Button
				type="button"
				onclick={loadImages}
				disabled={loading}
				aria-expanded={open}
				aria-controls={`${idPrefix}-images-${id}`}
			>
				{loading
					? 'Loading images…'
					: open
						? 'Close images'
						: value
							? 'Change image'
							: 'Choose image'}
			</Button>
		</div>
	</div>
	{#if error}<p
			class="text-ink"
			role="alert"
		>
			{error}
		</p>{/if}
	<div
		id={`${idPrefix}-images-${id}`}
		hidden={!open}
	>
		{#if open && images}
			{#if images.length === 0}<p>No backdrops available for this film.</p>{/if}
			<div
				class="grid max-h-96 grid-cols-[repeat(auto-fill,minmax(min(100%,8rem),1fr))] gap-3 overflow-y-auto p-1"
				role="group"
				aria-label={`Choose an image for ${title}`}
			>
				{#each images as path, index (path)}
					<button
						type="button"
						class="relative cursor-pointer overflow-hidden border-0 bg-surface p-0 focus-visible:outline-offset-0 aria-pressed:ring-3 aria-pressed:ring-ink"
						aria-label={`Select image ${index + 1} for ${title}`}
						aria-pressed={path === value}
						onclick={() => onchange(path)}
					>
						<img
							class="aspect-video w-full object-cover"
							src={resolve('/(api)/images/tmdb/[size]/[file]', {
								size: 'w500',
								file: path.slice(1)
							})}
							alt=""
							loading="lazy"
						/>
						{#if path === value}
							<span
								class="absolute right-2 bottom-2 bg-ink px-2 py-1 text-small text-paper"
							>
								Selected
							</span>
						{/if}
					</button>
				{/each}
			</div>
		{/if}
	</div>
</div>
