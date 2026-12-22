<script lang="ts">
	import { asset, resolve } from '$app/paths';
	import Eyebrow from '#lib/components/Eyebrow.svelte';
	import Accordion from '#lib/components/Accordion.svelte';
	import { ArrowRightIcon } from '@lucide/svelte';
	import { services, type StreamingService } from '#lib/services.js';
	import ScrollReveal from '#lib/components/ScrollReveal.svelte';
	import DownloadButton from '../DownloadButton.svelte';

	let { service }: { service: StreamingService } = $props();

	const steps = $derived([
		{
			title: 'Install Wianu',
			text: 'Open the download and drag Wianu into Applications.'
		},
		{
			title: `Add ${service.name}`,
			text:
				service.setup === 'manual'
					? `Click Continue, then Add Other Website… Enter ${service.name} and ${service.domain}, then click Add.`
					: `Click Continue, select ${service.name} and click Add Services.`,
			note: `Already using Wianu? Choose Add Site in the sidebar and enter ${service.domain}.`
		},
		{
			title: 'Sign in and watch',
			text: `Open ${service.name} from the sidebar. Playback depends on the website, your plan and your region.`
		}
	]);

	const canonical = $derived(`https://wianu.com/${service.slug}`);
</script>

<svelte:head>
	<title>{service.title}</title>
	<meta
		name="description"
		content={service.description}
	/>
	<link
		rel="canonical"
		href={canonical}
	/>
	<meta
		property="og:type"
		content="website"
	/>
	<meta
		property="og:site_name"
		content="Wianu"
	/>
	<meta
		property="og:title"
		content={service.title}
	/>
	<meta
		property="og:description"
		content={service.description}
	/>
	<meta
		property="og:url"
		content={canonical}
	/>
	<meta
		property="og:image"
		content={new URL(asset(service.feature.image), canonical).href}
	/>
	<meta
		property="og:image:alt"
		content={service.feature.alt}
	/>
</svelte:head>

<div class="space-y-(--space-section) pt-8 pb-20 lg:pt-16">
	<section class="page-container grid items-end gap-6 lg:grid-cols-2 lg:gap-16">
		<h1
			class="min-w-0 text-heading-display leading-[0.98] wrap-break-word lg:text-[clamp(4rem,7.5vw,8rem)]"
		>
			{service.name}<br />on Mac.
		</h1>
		<div>
			<p class="mb-6 max-w-(--measure-copy) text-lead leading-copy">
				{service.intro}
			</p>
			<DownloadButton />
			<p class="mt-4 max-w-md text-sm text-secondary">
				Use your own {service.name} account. Wianu is independent and isn't affiliated
				with {service.provider}.
			</p>
		</div>
		<figure class="min-w-0 lg:col-span-2">
			<enhanced:img
				src="#lib/assets/wianu-demo.png"
				alt={`Wianu on Mac showing ${service.name} in the sidebar, Continue Watching progress and a movie watchlist.`}
				class="block h-auto w-full rounded-xl shadow-xl max-sm:aspect-[4/5] max-sm:object-cover max-sm:object-left sm:rounded-2xl"
				fetchpriority="high"
			/>
			<Eyebrow
				as="figcaption"
				class="mt-4 text-secondary"
			>
				Wianu for macOS · Fictional titles and viewing progress
			</Eyebrow>
		</figure>
	</section>

	<section class="page-container">
		<ScrollReveal>
			<div class="grid items-center gap-8 lg:grid-cols-2 lg:gap-16">
				<div class="lg:col-start-2">
					<h2 class="max-w-xl min-w-0 text-heading-large wrap-break-word">
						{service.feature.heading}
					</h2>
					<p
						class="mt-6 max-w-(--measure-copy) text-xl leading-relaxed text-secondary"
					>
						{service.feature.text}
					</p>
				</div>
				<figure class="lg:col-start-1 lg:row-start-1">
					<img
						src={asset(service.feature.image)}
						alt={service.feature.alt}
						class="block aspect-[25/22] w-full"
					/>
					<Eyebrow
						as="figcaption"
						class="mt-4 text-secondary"
						>Wianu preview with fictional titles</Eyebrow
					>
				</figure>
			</div>
		</ScrollReveal>
	</section>

	<section class="bg-ink py-16 text-paper sm:py-24">
		<div
			class="page-container grid items-start gap-12 lg:grid-cols-2 lg:gap-16"
		>
			<div>
				<h2 class="mb-8 max-w-xl text-heading-large">Get started.</h2>
				<DownloadButton light />
			</div>
			<ol
				class="divide-y divide-white/25 border-y border-white/25 text-lg sm:text-xl"
				role="list"
			>
				{#each steps as step, index (step.title)}
					<li class="flex items-start gap-6 py-6">
						<span
							aria-hidden="true"
							class="text-lg leading-8 text-paper/70"
							>{String(index + 1).padStart(2, '0')}</span
						>
						<div>
							<h3 class="text-2xl leading-8">{step.title}</h3>
							<p
								class="mt-2 max-w-(--measure-copy) text-base leading-relaxed text-paper/80"
							>
								{step.text}
							</p>
							{#if step.note}
								<p
									class="mt-2 max-w-(--measure-copy) text-base leading-relaxed text-paper/80"
								>
									{step.note}
								</p>
							{/if}
						</div>
					</li>
				{/each}
			</ol>
		</div>
	</section>

	<div class="page-container space-y-(--space-section)">
		<section class="grid gap-8 border-t border-ink pt-8 lg:grid-cols-2">
			<h2 class="text-heading">Frequently asked questions</h2>
			<div>
				{#each service.faq as item (item.question)}
					<Accordion title={item.question}>
						<p class="max-w-(--measure-copy) leading-relaxed text-secondary">
							{item.answer}
						</p>
					</Accordion>
				{/each}
			</div>
		</section>

		<nav
			aria-labelledby="more-services"
			class="grid gap-8 border-t border-ink pt-8 lg:grid-cols-2"
		>
			<h2
				id="more-services"
				class="text-heading"
			>
				More services on Mac
			</h2>
			<div class="divide-y divide-line border-b border-line">
				{#each services as other (other.slug)}
					{#if other.slug !== service.slug}
						<a
							class="group flex items-center justify-between gap-6 py-6 text-heading-small no-underline hover:text-secondary active:text-ink"
							href={resolve('/(marketing)/[service]', { service: other.slug })}
						>
							{other.name}
							<ArrowRightIcon
								class="shrink-0 transition-transform group-hover:translate-x-1 motion-reduce:transition-none"
								size={32}
								strokeWidth={1.5}
								aria-hidden="true"
							/>
						</a>
					{/if}
				{/each}
			</div>
		</nav>
	</div>
</div>
