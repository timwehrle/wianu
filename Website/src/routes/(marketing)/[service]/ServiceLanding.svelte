<script lang="ts">
	import { asset, resolve } from '$app/paths';
	import Accordion from '#lib/components/Accordion.svelte';
	import Eyebrow from '#lib/components/Eyebrow.svelte';
	import TextLink from '#lib/components/TextLink.svelte';
	import { services, type StreamingService } from '#lib/services.js';
	import ScrollReveal from '#lib/components/ScrollReveal.svelte';
	import DownloadButton from '../DownloadButton.svelte';

	let { service }: { service: StreamingService } = $props();
	const steps = $derived([
		'Open the download and drag Wianu into Applications.',
		service.setup === 'manual'
			? `Click Continue, then Add Other Website… If you already use Wianu, choose Add Site in the sidebar. Enter ${service.name} as the name and ${service.domain} as the website, then click Add.`
			: `In Wianu, click Continue, select ${service.name} and click Add Services. If you already use Wianu, choose Add Site in the sidebar and enter ${service.domain}.`,
		`Choose ${service.name} in the sidebar, sign in and pick something to watch. Playback depends on your plan, region and the ${service.name} website.`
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
		content={new URL(asset(service.preview.image), canonical).href}
	/>
	<meta
		property="og:image:alt"
		content={service.preview.alt}
	/>
</svelte:head>

<div class="space-y-section pt-8 pb-20 lg:pt-14">
	<section
		class="page-container grid items-center gap-10 lg:grid-cols-2 lg:gap-16"
	>
		<div>
			<Eyebrow>Wianu for macOS</Eyebrow>
			<h1
				class="mt-6 text-heading-display leading-[0.98] lg:text-[clamp(4rem,7vw,7.25rem)]"
			>
				{service.name}<br />on Mac
			</h1>
			<p class="mt-6 mb-8 max-w-(--measure-copy) text-lead leading-copy">
				{service.intro}
			</p>
			<DownloadButton />
			<p class="mt-4 max-w-md text-sm text-secondary">
				Use your own {service.name} account. Wianu is independent and isn't affiliated
				with {service.provider}.
			</p>
		</div>
		<figure>
			<img
				class="block aspect-[25/22] w-full bg-panel"
				src={asset(service.preview.image)}
				alt={service.preview.alt}
				fetchpriority="high"
			/>
			<Eyebrow
				as="figcaption"
				class="mt-4"
				>{service.preview.feature} in Wianu · Fictional titles</Eyebrow
			>
		</figure>
	</section>

	<div class="page-container">
		<ScrollReveal
			><section class="border-t border-ink pt-8">
				<h2 class="max-w-4xl text-heading-large">
					{service.benefitsHeading}
				</h2>
				<div class="mt-12 grid gap-8 md:grid-cols-3">
					{#each service.benefits as benefit (benefit.title)}
						<article>
							<h3 class="text-3xl">{benefit.title}</h3>
							<p class="mt-4 max-w-sm leading-relaxed text-secondary">
								{benefit.text}
							</p>
						</article>
					{/each}
				</div>
			</section></ScrollReveal
		>
	</div>

	<section class="bg-ink py-16 text-paper sm:py-24">
		<div
			class="page-container grid items-start gap-12 lg:grid-cols-2 lg:gap-16"
		>
			<div>
				<h2 class="mb-8 max-w-xl text-heading-large">
					How to watch {service.name} on your Mac
				</h2>
				<DownloadButton light />
			</div>
			<ol
				class="divide-y divide-white/25 border-y border-white/25 text-lg sm:text-xl"
				role="list"
			>
				{#each steps as step, index (step)}
					<li class="flex items-start gap-6 py-6">
						<span
							aria-hidden="true"
							class="font-mono text-sm leading-7 text-white/65"
							>{String(index + 1).padStart(2, '0')}</span
						>
						<p>{step}</p>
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
			aria-label="Other streaming services"
			class="border-t border-ink pt-8"
		>
			<h2 class="text-heading">More services on Mac</h2>
			<div class="mt-8 flex flex-wrap gap-8">
				{#each services as other (other.slug)}
					{#if other.slug !== service.slug}
						<TextLink
							href={resolve('/(marketing)/[service]', { service: other.slug })}
							>{other.name} on Mac</TextLink
						>
					{/if}
				{/each}
			</div>
		</nav>
	</div>
</div>
