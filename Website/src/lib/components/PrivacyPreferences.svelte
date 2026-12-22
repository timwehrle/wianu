<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	import { XIcon } from '@lucide/svelte';
	import { onMount, tick } from 'svelte';
	import { prefersReducedMotion } from 'svelte/motion';
	import { fly } from 'svelte/transition';
	import { afterNavigate } from '$app/navigation';
	import { resolve } from '$app/paths';
	import { page } from '$app/state';
	import {
		cleanReferrer,
		consentCookieValue,
		isAdminPath,
		readConsent,
		settingsEvent,
		trackerUrl,
		websiteId,
		type AnalyticsConsent
	} from '#lib/privacy/analytics.js';

	type Tracker = { track: (payload: Record<string, unknown>) => Promise<void> };
	let ready = $state(false);
	let consent = $state<AnalyticsConsent | null>(null);
	let settingsOpen = $state(false);
	let storageUnavailable = $state(false);
	let tracker: HTMLScriptElement | undefined;
	let lastTrackedPath: string | undefined;
	let rejectedThisVisit = false;
	let settingsTrigger: HTMLElement | null = null;
	let preferences = $state<HTMLElement>();
	let noticeHeight = $state(0);
	let noticeSpace = $state(0);
	let announcement = $state('');
	let initialNoticeAnnounced = false;
	const inlineNotice = $derived(Boolean(page.params.service) && !settingsOpen);

	const noticeVisible = $derived(
		ready &&
			(settingsOpen || (consent === null && !isAdminPath(page.url.pathname)))
	);

	function revealFocusedElement(target: HTMLElement) {
		if (
			!noticeVisible ||
			!preferences ||
			document.activeElement !== target ||
			target === document.body ||
			target === document.documentElement
		) {
			return;
		}

		const panel = preferences.getBoundingClientRect();
		const focused = target.getBoundingClientRect();

		if (preferences.contains(target)) {
			if (
				target !== preferences &&
				(focused.top < panel.top + 8 || focused.bottom > panel.bottom - 8)
			) {
				target.scrollIntoView({
					block: 'nearest',
					inline: 'nearest',
					behavior: 'instant'
				});
			}

			return;
		}

		if (getComputedStyle(preferences).position !== 'fixed') {
			return;
		}

		if (
			focused.right > panel.left &&
			focused.left < panel.right &&
			focused.bottom > panel.top - 12 &&
			focused.top < panel.bottom
		) {
			window.scrollBy({
				top: focused.bottom - panel.top + 12,
				behavior: 'instant'
			});
		}
	}

	function updateNoticeSpace() {
		if (
			!noticeVisible ||
			inlineNotice ||
			!preferences ||
			getComputedStyle(preferences).position !== 'fixed'
		) {
			noticeSpace = 0;
		} else {
			const panel = preferences.getBoundingClientRect();

			noticeSpace = Math.ceil(
				panel.height + window.innerHeight - panel.bottom + 12
			);
		}

		document.documentElement.style.setProperty(
			'--privacy-notice-space',
			`${noticeSpace}px`
		);
		const focused = document.activeElement;

		if (focused instanceof HTMLElement) {
			requestAnimationFrame(() => revealFocusedElement(focused));
		}
	}

	$effect(() => {
		if (!ready) {
			return;
		}

		void noticeHeight;
		updateNoticeSpace();
	});

	$effect(() => {
		if (noticeVisible && !settingsOpen && !initialNoticeAnnounced) {
			initialNoticeAnnounced = true;
			announcement =
				'Optional site analytics are off. Choose Allow or Reject in the Site analytics region, or open Privacy settings in the footer.';
		}
	});

	function canTrack(): boolean {
		return (
			!import.meta.env.DEV &&
			consent === 'granted' &&
			!rejectedThisVisit &&
			readConsent(document.cookie) === 'granted' &&
			navigator.doNotTrack !== '1' &&
			navigator.doNotTrack !== 'yes' &&
			!isAdminPath(window.location.pathname)
		);
	}

	function trackDownload(event: MouseEvent) {
		const link =
			event.target instanceof Element ? event.target.closest('a') : null;

		if (
			link?.origin === window.location.origin &&
			link.pathname === resolve('download')
		) {
			track('download-click');
		}
	}

	function trackPage() {
		track();
	}

	function track(name?: 'download-click') {
		if (!canTrack()) {
			return;
		}

		const umami = (window as Window & { umami?: Tracker }).umami;
		const path = window.location.pathname;

		if (!umami || (!name && path === lastTrackedPath)) {
			return;
		}

		if (!name) {
			lastTrackedPath = path;
		}

		void umami.track({
			...(name && { name }),
			website: websiteId,
			hostname: window.location.hostname,
			url: path,
			title: document.title,
			referrer: cleanReferrer(document.referrer),
			language: navigator.language,
			screen: `${window.screen.width}x${window.screen.height}`
		});
	}

	function startAnalytics() {
		if (!canTrack()) {
			return;
		}

		if (tracker) {
			trackPage();

			return;
		}

		tracker = document.createElement('script');
		tracker.src = trackerUrl;
		tracker.defer = true;
		tracker.dataset.websiteId = websiteId;
		tracker.dataset.autoTrack = 'false';
		tracker.dataset.doNotTrack = 'true';
		tracker.dataset.excludeSearch = 'true';
		tracker.dataset.excludeHash = 'true';
		tracker.onload = trackPage;

		tracker.onerror = () => {
			tracker?.remove();
			tracker = undefined;
		};

		document.head.append(tracker);
	}

	async function closeSettings() {
		// The first-visit notice opens automatically and has no focus target to restore.
		const returnTarget = preferences?.contains(document.activeElement)
			? settingsTrigger
			: null;

		settingsOpen = false;
		settingsTrigger = null;
		await tick();

		if (returnTarget?.isConnected) {
			returnTarget.focus();
		}
	}

	function choose(choice: AnalyticsConsent) {
		consent = choice;
		rejectedThisVisit = choice === 'denied';
		lastTrackedPath = undefined;

		try {
			document.cookie = consentCookieValue(
				choice,
				window.location.protocol === 'https:'
			);
			storageUnavailable = readConsent(document.cookie) !== choice;
		} catch {
			storageUnavailable = true;
		}

		if (choice === 'granted') {
			startAnalytics();
		}

		announcement = storageUnavailable
			? 'Your choice could not be saved. Analytics is off.'
			: choice === 'granted'
				? 'Site analytics allowed.'
				: 'Site analytics rejected.';
		void closeSettings();
	}

	onMount(() => {
		consent = readConsent(document.cookie);
		ready = true;
		startAnalytics();

		const openSettings = async (event: Event) => {
			const trigger = (event as CustomEvent<{ trigger?: HTMLElement }>).detail
				?.trigger;

			settingsTrigger = trigger?.isConnected
				? trigger
				: document.activeElement instanceof HTMLElement
					? document.activeElement
					: null;
			settingsOpen = true;
			await tick();

			if (preferences) {
				const floating = getComputedStyle(preferences).position === 'fixed';

				preferences.focus({ preventScroll: floating });

				if (!floating) {
					preferences.scrollIntoView({ block: 'start', behavior: 'instant' });
				}
			}
		};

		const handleFocus = (event: FocusEvent) => {
			const target = event.target;

			if (target instanceof HTMLElement) {
				requestAnimationFrame(() => revealFocusedElement(target));
			}
		};

		const handleKeydown = (event: KeyboardEvent) => {
			if (
				event.key === 'Escape' &&
				settingsOpen &&
				consent !== null &&
				event.target instanceof Node &&
				preferences?.contains(event.target)
			) {
				event.stopPropagation();
				void closeSettings();
			}
		};

		window.addEventListener(settingsEvent, openSettings);
		document.addEventListener('focusin', handleFocus);
		document.addEventListener('keydown', handleKeydown);
		window.addEventListener('resize', updateNoticeSpace);

		return () => {
			window.removeEventListener(settingsEvent, openSettings);
			document.removeEventListener('focusin', handleFocus);
			document.removeEventListener('keydown', handleKeydown);
			window.removeEventListener('resize', updateNoticeSpace);
			document.documentElement.style.removeProperty('--privacy-notice-space');
			tracker?.remove();
		};
	});

	afterNavigate(() => {
		if (!ready) {
			return;
		}

		consent = rejectedThisVisit ? 'denied' : readConsent(document.cookie);
		startAnalytics();
	});
</script>

<svelte:window onclick={trackDownload} />

<p
	class="sr-only"
	role="status"
	aria-atomic="true"
>
	{announcement}
</p>

{#if noticeVisible}
	<section
		bind:this={preferences}
		bind:offsetHeight={noticeHeight}
		id="privacy-preferences"
		class={inlineNotice
			? 'page-container flex flex-col gap-3 border-y border-line py-3 text-ink sm:flex-row sm:items-center sm:justify-between'
			: 'fixed right-(--page-gutter) bottom-5 z-20 order-last max-h-[calc(100dvh-var(--page-top))] w-[min(26rem,calc(100%-2*var(--page-gutter)))] scroll-my-(--page-top) scroll-py-3 overflow-y-auto border border-line bg-white p-6 text-ink focus-visible:outline-(length:--focus-width) focus-visible:outline-offset-(--focus-offset) focus-visible:outline-ink [@media(max-height:480px)]:relative [@media(max-height:480px)]:right-auto [@media(max-height:480px)]:bottom-auto [@media(max-height:480px)]:mx-(--page-gutter) [@media(max-height:480px)]:mt-group [@media(max-height:480px)]:mb-(--page-top) [@media(max-height:480px)]:max-h-none [@media(max-height:480px)]:self-end [@media(max-height:480px)]:overflow-visible'}
		transition:fly={{
			y: 12,
			duration: inlineNotice || prefersReducedMotion.current ? 0 : 220
		}}
		aria-labelledby="privacy-title"
		aria-describedby="privacy-description"
		tabindex="-1"
	>
		<div>
			<div
				class={inlineNotice
					? 'sr-only'
					: 'mb-related flex flex-wrap items-center gap-3'}
			>
				<h2
					id="privacy-title"
					class="flex-auto text-[1.75rem] leading-copy"
				>
					Site analytics
				</h2>
				{#if consent !== null && settingsOpen}
					<span class="text-sm text-[#56544e]"
						>{consent === 'granted' ? 'Allowed' : 'Rejected'}</span
					>
					<Button
						size="icon"
						aria-label="Close privacy settings"
						onclick={closeSettings}
					>
						<XIcon
							size="var(--icon-size)"
							strokeWidth={1}
							aria-hidden="true"
						/>
					</Button>
				{/if}
			</div>
			<p
				id="privacy-description"
				class="text-sm/body text-[#56544e]"
			>
				Optional, cookie-free analytics to understand visits and download
				clicks.
				<a
					class="whitespace-nowrap text-[#1d1d1f] underline-offset-[0.2em]"
					href={resolve('privacy-policy#analytics-settings')}>Details</a
				>
			</p>
		</div>
		<div
			class={inlineNotice
				? 'flex shrink-0 gap-related'
				: 'mt-5 flex flex-wrap gap-3'}
		>
			<Button
				class={inlineNotice ? 'flex-1 py-2! text-sm' : 'flex-1 text-sm'}
				type="button"
				onclick={() => choose('denied')}
				aria-label="Reject analytics">Reject</Button
			>
			<Button
				class={inlineNotice ? 'flex-1 py-2! text-sm' : 'flex-1 text-sm'}
				type="button"
				onclick={() => choose('granted')}
				aria-label="Allow analytics">Allow</Button
			>
		</div>
	</section>
{/if}

{#if noticeSpace > 0}
	<div
		class="order-last shrink-0 [@media(max-height:480px)]:hidden"
		aria-hidden="true"
		style:height={`${noticeSpace}px`}
	></div>
{/if}

{#if storageUnavailable}
	<p
		class="fixed right-(--page-gutter) bottom-1 z-21 rounded-full bg-paper px-3 py-2 text-sm text-ink"
	>
		Choice not saved. Analytics is off.
	</p>
{/if}
