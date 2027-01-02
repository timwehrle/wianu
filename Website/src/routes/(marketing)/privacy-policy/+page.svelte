<script lang="ts">
	import Button from '#lib/components/Button.svelte';
	import LegalPage from '#lib/components/LegalPage.svelte';
	import { openPrivacySettings } from '#lib/privacy/analytics.js';
</script>

<svelte:head>
	<title>Privacy Policy - wianu</title>
	<meta
		name="description"
		content="How Wianu handles searches, watchlist imports and analytics, and how to manage your privacy settings."
	/>
</svelte:head>

<LegalPage title="Privacy policy">
	<p class="mb-block text-sm text-secondary">Last updated 1 January 2027</p>
	<section>
		<h2>Who handles your data</h2>
		<p>
			This notice covers the Wianu website, our API, app analytics and update
			requests. Tim Wehrle is the data controller.
		</p>
		<address class="mt-stack">
			Tim Wehrle<br />
			Senefelderstraße 37A, 70176 Stuttgart, Germany<br />
			<a href="mailto:hello@wianu.com">hello@wianu.com</a>
		</address>
		<p class="mt-stack">
			Streaming services you open in Wianu handle your data under their own
			privacy policies.
		</p>
	</section>
	<section
		id="analytics-settings"
		class="scroll-mt-(--page-top)"
	>
		<h2>Website analytics</h2>
		<p>
			Website analytics is off until you agree. You can reject it without losing
			access, or withdraw consent here or in the footer under “Privacy
			settings”. We respect Do Not Track.
		</p>
		<Button
			class="mt-5"
			variant="primary"
			type="button"
			onclick={openPrivacySettings}>Change analytics choice</Button
		>
		<p class="mt-5">
			We remember your choice for 180 days in the <code
				>wianu_analytics_consent</code
			> cookie. It stores your choice and the preference version only. We use no advertising
			trackers.
		</p>
		<p>
			With your consent, we use Umami to improve the website. It records page
			paths and titles, download clicks, referring pages, browser and language,
			operating system, device type, screen size and approximate location. We
			exclude admin pages and strip query strings and fragments from page and
			referrer URLs.
		</p>
		<p>
			Website analytics relies on consent under Article 6(1)(a) GDPR and § 25(1)
			TDDDG. Withdrawing consent stops future collection without affecting
			earlier lawful processing.
		</p>
	</section>
	<section
		id="app-analytics"
		class="scroll-mt-(--page-top)"
	>
		<h2>Mac app analytics</h2>
		<p>
			<strong>App analytics are off by default.</strong> You can opt in during setup
			or change “Share usage analytics” in Settings → General at any time. Your website
			choice is separate.
		</p>
		<p>
			If you turned on sharing yourself in an older version, Wianu keeps that
			choice when switching to TelemetryDeck. The old default does not carry
			over.
		</p>
		<p>
			If you opt in, Wianu uses TelemetryDeck to see which features and
			streaming services people use and where links or imports fail. This
			includes choices you make during setup and whether you look for movies or
			TV shows.
		</p>
		<p>
			TelemetryDeck also collects basic details about your Mac, time zone, macOS
			version and Wianu version. It uses a random ID to count how often you use
			the app.
		</p>
		<p>
			TelemetryDeck events exclude titles, search text, watchlist contents,
			playback history, recommendation moods and streaming URLs. Turning sharing
			off stops collection and discards unsent events on your Mac. It does not
			erase events already received.
		</p>
	</section>
	<section>
		<h2>Where analytics data goes</h2>
		<p>
			The app sends events directly to
			<a href="https://telemetrydeck.com/privacy/">TelemetryDeck</a>, which
			receives your IP address when you connect.
		</p>
		<p>
			The website and older Mac app versions use Umami. In those app versions,
			analytics are on by default unless you turn sharing off. Umami processes
			your IP address in Germany to estimate your location. It does not store
			the raw address in its analytics database, though server logs may include
			it. Umami records remain until we delete them manually.
		</p>
	</section>
	<section>
		<h2>Search, recommendations and film images</h2>
		<p>
			Our API uses <a href="https://www.themoviedb.org/privacy-policy"
				>The Movie Database (TMDB)</a
			> for search results, recommendations, film details and images, including Wianu
			Weekly and the homepage backdrop. The app can also look up a watchlist title
			and year in the background. Opening Watchlist or Watched sends saved media IDs
			to our API to check streaming availability and fill in missing details. Wianu
			caches these results on your Mac for 24 hours.
		</p>
		<p>
			Depending on the request, we send TMDB search terms, titles, years, media
			IDs, filters, language, region or image paths. TMDB receives our server's
			IP address. We do not forward your IP address, cookies or browser headers.
			Avoid including personal details in searches.
		</p>
		<p>
			We reuse cached searches for up to two minutes, media details for 30
			minutes and images for 24 hours. We process requests to provide the
			features you use under Article 6(1)(b) GDPR. Our legitimate interest in
			displaying recommendations is the basis for website imagery and film
			details under Article 6(1)(f) GDPR.
		</p>
	</section>
	<section>
		<h2>Streaming title links</h2>
		<p>
			When you open a provider from a title, Wianu sends the media type and TMDB
			ID to our API. With Share usage analytics enabled, the app also sends the
			selected provider. We count those lookups and missing links by provider
			and title and record the last lookup time. These counters contain no user
			or device ID. We keep up to 10,000 records and remove entries inactive for
			over 90 days when recording new lookups.
		</p>
		<p>
			Choosing Show Details in Continue Watching can send the selected service
			and content ID to our API. If there is no match, the app can search by
			title. The app does not send your queue, profile ID or playback progress.
		</p>
	</section>
	<section>
		<h2>Letterboxd imports</h2>
		<p>
			Your CSV stays on your Mac. The app sends short Letterboxd film IDs to our
			API in batches to find matching TMDB IDs. It may then request film details
			or search by title and year. We use this information to provide the import
			under Article 6(1)(b) GDPR.
		</p>
		<p>
			To improve matching, we count requests for missing IDs and record the
			provider, film ID and last request time. These records contain no user or
			device ID. We review missing matches and keep confirmed film ID pairs for
			future imports.
		</p>
		<p>
			We keep up to 10,000 missing-ID records and remove those inactive for over
			90 days when we record new misses. Our legitimate interest is improving
			match accuracy under Article 6(1)(f) GDPR.
		</p>
	</section>
	<section>
		<h2>Hosting and security</h2>
		<p>
			We host Wianu with <a href="https://www.hetzner.com/legal/privacy-policy/"
				>Hetzner</a
			> in Germany. To deliver requests, diagnose errors and prevent abuse, we process
			IP addresses and may log requested URLs, browser details, request IDs, timestamps,
			methods, routes, response codes, timings and errors. We keep logs as needed
			for these purposes, security investigations or legal obligations.
		</p>
		<p>
			We temporarily track IP addresses to limit API requests and admin login
			attempts. Inactive API entries are eligible for removal after ten minutes
			during subsequent traffic. Signing in as an administrator sets a <code
				>wianu_admin</code
			> session cookie for up to 12 hours.
		</p>
		<p>
			Our legitimate interests are operating a secure, reliable service and
			respecting your privacy choices under Article 6(1)(f) GDPR. The preference
			and admin cookies are necessary for these functions under § 25(2)(2)
			TDDDG.
		</p>
	</section>
	<section>
		<h2>Downloads, updates and links</h2>
		<p>
			The app checks wianu.com for updates. <a
				href="https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement"
				>GitHub</a
			> hosts app downloads and updates. When you download a file or follow an external
			link, the destination receives your IP address and other connection details
			under its own privacy policy.
		</p>
	</section>
	<section>
		<h2>Email</h2>
		<p>
			We use your email address and message to reply. We keep correspondence
			until we resolve your enquiry and any legal retention period ends. Article
			6(1)(b) GDPR applies to contract enquiries. For other messages, we rely on
			our legitimate interest in responding under Article 6(1)(f) GDPR.
		</p>
	</section>
	<section>
		<h2>Your rights</h2>
		<p>
			Email <a href="mailto:hello@wianu.com">hello@wianu.com</a> to request access,
			correction, deletion, restriction or a portable copy of your data, where applicable.
		</p>
		<p>
			<strong
				>You may object to processing based on legitimate interests for reasons
				relating to your particular situation.</strong
			>
		</p>
		<p>
			You can also complain to a data protection authority, including the <a
				href="https://www.baden-wuerttemberg.datenschutz.de/"
				>State Commissioner for Data Protection and Freedom of Information
				Baden-Württemberg</a
			>.
		</p>
		<p>
			Browsing requires only the connection data needed to deliver the site. We
			do not use your data for automated decision-making or profiling.
		</p>
	</section>
</LegalPage>
