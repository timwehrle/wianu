<p align="center">
  <a href="Assets/WianuIcon-dark.png#gh-light-mode-only"><img src="Assets/WianuIcon-dark.png" width="120" alt="Wianu app icon"></a>
  <a href="Assets/WianuIcon.png#gh-dark-mode-only"><img src="Assets/WianuIcon.png" width="120" alt="Wianu app icon"></a>
</p>

<p align="center">
  <a href="Assets/wianu-wordmark.svg#gh-light-mode-only"><img src="Assets/wianu-wordmark.svg" width="240" alt="wianu"></a>
  <a href="Assets/wianu-wordmark-light.svg#gh-dark-mode-only"><img src="Assets/wianu-wordmark-light.svg" width="240" alt="wianu"></a>
</p>

<p align="center">
  All your streaming. One home.
</p>

<br>

<img src="Assets/wianu-home.png" alt="Wianu showing streaming services, Continue Watching, and a watchlist alongside Apple TV">

A macOS app for keeping streaming websites, shows, and movies in one place.
Browse your services, search across them and keep a watchlist.

Requires macOS 26 or later and an account with each streaming service you use.
Playback depends on the provider, your subscription and your region.

## Installation

Install Wianu with [Homebrew](https://brew.sh/):

```bash
brew install --cask timwehrle/tap/wianu
```

Or download the DMG from the [latest release](https://github.com/timwehrle/wianu/releases/latest)
and drag Wianu into Applications.

## Getting started

1. Open Wianu and select **Add Site** in the sidebar.
2. Enter the site's name and URL.
3. Optionally add a search URL, such as `https://example.com/search?q={query}`.
   Wianu suggests one for known sites.
4. Sign in and use the site as you would in a browser.

## Search by service

Choose a provider in the site editor. Type `netflix: Dune` to search Netflix
or `mine: Dune` to search all your services. Type `netflix:` to browse.

## Subscriptions

Open **Subscriptions** and click **Add cost** next to a site. Choose a suggested
plan or enter what you pay each month or year. You can edit any suggested price.
Choose **Add date** to see when your next payment is due.

Wianu shows monthly and yearly totals for each currency. Your costs stay on
your Mac. Removing a cost or deleting a site won’t cancel your subscription.

## Continue Watching

Continue Watching shows titles from supported services in the sidebar.
Click refresh to update them. Lists are saved on your Mac.
Your streaming service syncs playback progress across devices.

## Watchlist

Click the bookmark button to save a movie.
Use **Add Movie** in the sidebar to enter one manually.

To import from Letterboxd:

1. Export your Letterboxd data.
2. Select **Import Letterboxd CSV…** under Watchlist.
3. Choose your watchlist CSV file.

## Development

Open `Wianu.xcodeproj` in Xcode. Build the **Wianu** scheme.

Or build from the command line:

```bash
make build
```

Install the development tools:

```bash
brew install swiftlint
pnpm install --frozen-lockfile
```

Run checks before submitting a change:

```bash
make check
```

This checks formatting, lint, and tests.
Use `make format` to format Swift and JavaScript, or `make lint` to check them.

The app tools and `Website` share one pnpm workspace and lockfile.
Start the website with `pnpm --filter website dev`.

Run `make help` to see all commands.

## Privacy

Your sites, Continue Watching lists, and watchlist stay on your Mac.
Sign-in and playback happen in the embedded browser.
Movie and TV metadata comes from Wianu's backend.

Wianu sends usage events to self-hosted Umami by default. Turn analytics off in
**Settings → General**. See the [privacy policy](https://wianu.com/privacy-policy#app-analytics)
for details about the data collected.

## Feature requests

Share ideas using the [feature request template](.github/ISSUE_TEMPLATE/feature-request.md).

## License

See [LICENSE](LICENSE).
