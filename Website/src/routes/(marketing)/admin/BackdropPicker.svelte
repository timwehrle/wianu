<script lang="ts">
	import { resolve } from '$app/paths';
	import Button from '#lib/components/Button.svelte';

	let {
		id,
		title,
		value,
		onchange
	}: {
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
				resolve('/(marketing)/admin/images/[id]', { id: String(id) })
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

<div class="artwork">
	<input
		type="hidden"
		name="backdrop"
		value={value ?? ''}
	/>
	<p class="artwork-label">Image</p>
	<div class="preview">
		{#if value}
			<img
				class="current"
				src={resolve('/(api)/images/tmdb/[size]/[file]', {
					size: 'w500',
					file: value.slice(1)
				})}
				alt={`Selected image for ${title}`}
			/>
		{:else}
			<div class="placeholder">No image selected</div>
		{/if}
		<div class="preview-actions">
			<p>
				{value ? 'Selected image' : 'The poster will be used if available.'}
			</p>
			<Button
				type="button"
				onclick={loadImages}
				disabled={loading}
				aria-expanded={open}
				aria-controls={`images-${id}`}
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
			class="error"
			role="alert"
		>
			{error}
		</p>{/if}
	<div
		id={`images-${id}`}
		hidden={!open}
	>
		{#if open && images}
			{#if images.length === 0}<p>No backdrops available for this film.</p>{/if}
			<div
				class="images"
				role="group"
				aria-label={`Choose an image for ${title}`}
			>
				{#each images as path, index (path)}
					<button
						type="button"
						class:selected={path === value}
						aria-label={`Select image ${index + 1} for ${title}`}
						aria-pressed={path === value}
						onclick={() => onchange(path)}
					>
						<img
							src={resolve('/(api)/images/tmdb/[size]/[file]', {
								size: 'w500',
								file: path.slice(1)
							})}
							alt=""
							loading="lazy"
						/>
						{#if path === value}<span class="selected-label">Selected</span
							>{/if}
					</button>
				{/each}
			</div>
		{/if}
	</div>
</div>

<style lang="scss">
	.artwork {
		display: grid;
		gap: var(--space-3);
		margin-top: var(--space-6);
		margin-left: calc(var(--space-12) + var(--space-3));
		min-width: 0;
	}
	.artwork-label {
		font-weight: var(--weight-semibold);
	}
	.preview {
		display: flex;
		flex-wrap: wrap;
		gap: var(--space-4);
		align-items: center;
	}
	.current,
	.placeholder {
		width: min(100%, 16rem);
		aspect-ratio: 16 / 9;
		border-radius: var(--space-3);
	}
	.current {
		object-fit: cover;
	}
	.placeholder {
		display: grid;
		place-items: center;
		padding: var(--space-4);
		background: var(--surface);
		color: var(--muted-foreground);
		text-align: center;
	}
	.preview-actions {
		display: grid;
		justify-items: start;
		gap: var(--space-3);
	}
	.preview-actions p {
		color: var(--muted-foreground);
		font-size: var(--text-small);
	}
	.error {
		color: var(--accent-text);
	}
	.images {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(min(100%, 8rem), 1fr));
		gap: var(--space-3);
		max-height: 24rem;
		overflow-y: auto;
		padding: var(--space-1);
	}
	.images button {
		position: relative;
		padding: 0;
		border: 0;
		border-radius: var(--space-2);
		background: var(--surface);
		cursor: pointer;
		overflow: hidden;
	}
	.images button.selected {
		box-shadow: 0 0 0 3px var(--accent);
	}
	.images button:focus-visible {
		outline-offset: 0;
	}
	.images img {
		width: 100%;
		aspect-ratio: 16 / 9;
		object-fit: cover;
	}
	.selected-label {
		position: absolute;
		right: var(--space-2);
		bottom: var(--space-2);
		padding: var(--space-1) var(--space-2);
		border-radius: 999px;
		background: #1d1d1f;
		color: #fff;
		font-size: var(--text-small);
	}
</style>
