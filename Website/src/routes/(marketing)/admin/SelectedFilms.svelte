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

<section aria-labelledby="selected-films-title">
	<div class="mb-8 flex flex-wrap items-baseline justify-between gap-4">
		<div>
			<h2
				class="text-heading"
				id="selected-films-title"
			>
				{selection ? selection.week : 'New issue'}
			</h2>
			<p class="text-small text-secondary">
				{selection ? 'Published' : 'Not published'}
			</p>
		</div>
		<div class="flex flex-wrap items-center gap-4">
			<span class="text-small text-secondary">{selected.length} of 5 films</span
			>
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
			class="my-4 text-secondary"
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
		<ol class="list-none">
			{#each selected as movie, index (movie.id)}
				<li class="border-t border-line pt-6 pb-8">
					<input
						type="hidden"
						name="movieId"
						value={movie.id}
					/>
					<div
						class="grid grid-cols-[3rem_minmax(0,1fr)] items-start gap-3 min-[576px]:grid-cols-[3rem_minmax(0,1fr)_auto]"
					>
						<span
							class="font-sans text-title leading-(--leading-heading) whitespace-nowrap text-secondary"
							aria-hidden="true">{String(index + 1).padStart(2, '0')}</span
						>
						<div class="min-w-0">
							<h3 class="wrap-anywhere text-title">{movie.title}</h3>
							{#if movie.releaseDate}<p class="mt-1 text-small text-secondary">
									{movie.releaseDate.slice(0, 4)}
								</p>{/if}
						</div>
						<div
							class="col-start-2 flex flex-wrap gap-1 min-[576px]:col-start-3 min-[576px]:row-start-1"
						>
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
					<div class="mt-6 ml-15 grid min-w-0 gap-2">
						<label
							class="font-semibold"
							for={`reason-${movie.id}`}
							>Why did you pick {movie.title}? (optional)</label
						>
						<textarea
							class="min-h-(--control-size) rounded-none border border-line bg-paper px-5 py-3 text-ink focus-visible:outline-offset-0 w-full min-w-0 resize-y"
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
		{#if selected.length === 0}<p class="my-4 text-secondary">
				Search for a film and select Add to build this issue.
			</p>{/if}
	</form>
</section>
