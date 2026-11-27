<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	import BackdropPicker from './BackdropPicker.svelte';
	import type { WeeklyEntry, WeeklySelectionMovie } from '#lib/weekly/types.js';
	import { ArrowDownIcon, ArrowUpIcon, XIcon } from '@lucide/svelte';

	let {
		selected,
		selection,
		message,
		onMove,
		onRemove,
		onReasonChange,
		onBackdropChange
	}: {
		selected: WeeklySelectionMovie[];
		selection: WeeklyEntry | null;
		message?: string;
		onMove: (index: number, direction: number) => void;
		onRemove: (id: number) => void;
		onReasonChange: (id: number, reason: string) => void;
		onBackdropChange: (id: number, path: string | null) => void;
	} = $props();
</script>

<section
	class="selected-films"
	aria-labelledby="selected-films-title"
>
	<div class="selection-heading">
		<div>
			<h2
				class="admin-heading"
				id="selected-films-title"
			>
				{selection ? selection.week : 'New issue'}
			</h2>
			<p>
				{selection ? 'Published' : 'Not published'}
			</p>
		</div>
		<div class="selection-actions">
			<span>{selected.length} of 5 films</span>
			<Button
				variant="primary"
				type="submit"
				form="issue-form"
				name="operation"
				value={selection ? 'update' : 'publish'}
				disabled={selected.length !== 5}
				>{selection ? 'Update issue' : 'Publish issue'}</Button
			>
		</div>
	</div>

	{#if message}
		<p
			class="message"
			role="status"
		>
			{message}
		</p>
	{/if}

	<form
		id="issue-form"
		method="POST"
		action={selection ? `?/save&week=${selection.week}` : '?/save'}
	>
		<input
			type="hidden"
			name="week"
			value={selection?.week ?? ''}
		/>
		<ol>
			{#each selected as movie, index (movie.id)}
				<li>
					<input
						type="hidden"
						name="movieId"
						value={movie.id}
					/>
					<div class="film-heading">
						<span
							class="position"
							aria-hidden="true">{String(index + 1).padStart(2, '0')}</span
						>
						<div class="film-title">
							<h3>{movie.title}</h3>
							{#if movie.releaseDate}<p>{movie.releaseDate.slice(0, 4)}</p>{/if}
						</div>
						<div class="controls">
							<Button
								size="icon"
								type="button"
								aria-label={`Move ${movie.title} up`}
								disabled={index === 0}
								onclick={() => onMove(index, -1)}
							>
								<ArrowUpIcon
									size="var(--icon-size)"
									strokeWidth={1.5}
									aria-hidden="true"
								/>
							</Button>
							<Button
								size="icon"
								type="button"
								aria-label={`Move ${movie.title} down`}
								disabled={index === selected.length - 1}
								onclick={() => onMove(index, 1)}
							>
								<ArrowDownIcon
									size="var(--icon-size)"
									strokeWidth={1.5}
									aria-hidden="true"
								/>
							</Button>
							<Button
								size="icon"
								type="button"
								aria-label={`Remove ${movie.title}`}
								onclick={() => onRemove(movie.id)}
							>
								<XIcon
									size="var(--icon-size)"
									strokeWidth={1.5}
									aria-hidden="true"
								/>
							</Button>
						</div>
					</div>
					<BackdropPicker
						id={movie.id}
						title={movie.title}
						value={movie.backdropPath}
						onchange={(path) => onBackdropChange(movie.id, path)}
					/>
					<div class="reason-field">
						<label for={`reason-${movie.id}`}
							>Why did you pick {movie.title}? (optional)</label
						>
						<textarea
							class="admin-field"
							id={`reason-${movie.id}`}
							name="reason"
							value={movie.reason}
							oninput={(event) =>
								onReasonChange(movie.id, event.currentTarget.value)}
							maxlength="500"
							rows="3"></textarea>
					</div>
				</li>
			{/each}
		</ol>
		{#if selected.length === 0}<p class="empty">
				Search for a film and select Add to build this issue.
			</p>{/if}
	</form>
</section>

<style lang="scss">
	.selection-heading {
		display: flex;
		align-items: baseline;
		justify-content: space-between;
		gap: var(--space-4);
		flex-wrap: wrap;
		margin-bottom: var(--space-8);

		p,
		span {
			color: var(--muted-foreground);
			font-size: var(--text-small);
		}
	}

	ol {
		list-style: none;

		li {
			padding: var(--space-6) 0 var(--space-8);
			border-top: var(--border-width) solid var(--border);
		}
	}

	.film-heading {
		display: grid;
		grid-template-columns: var(--space-12) minmax(0, 1fr);
		align-items: start;
		gap: var(--space-3);

		@include at-least(small) {
			grid-template-columns: var(--space-12) minmax(0, 1fr) auto;
		}
	}

	.position {
		color: var(--muted-foreground);
		font-family: var(--font-serif);
		font-size: var(--text-title);
		line-height: var(--leading-heading);
	}

	.film-title {
		min-width: 0;

		h3 {
			font-size: var(--text-title);
			overflow-wrap: anywhere;
		}

		p {
			margin-top: var(--space-1);
			color: var(--muted-foreground);
			font-size: var(--text-small);
		}
	}

	.controls {
		display: flex;
		flex-wrap: wrap;
		grid-column: 2;
		gap: var(--space-1);

		@include at-least(small) {
			grid-column: 3;
			grid-row: 1;
		}
	}

	.reason-field {
		grid-template-columns: minmax(0, 1fr);
		display: grid;
		gap: var(--space-2);
		margin-top: var(--space-6);
		margin-left: calc(var(--space-12) + var(--space-3));

		label {
			font-weight: var(--weight-semibold);
		}

		textarea {
			width: 100%;
			min-width: 0;
			resize: vertical;
		}
	}

	.selection-actions {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: var(--space-4);
	}

	.empty,
	.message {
		margin-block: var(--space-4);
		color: var(--muted-foreground);
	}
</style>
