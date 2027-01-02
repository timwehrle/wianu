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

Save movies and TV shows from search, bookmark a page, or choose **Add Title**
under **Saved Titles** in the sidebar. Open **Watchlist** to browse the poster
grid and sort by date added, title, TMDB rating, or release year.

Choose providers in your site settings to filter by service. **Surprise Me**
picks from the filtered titles streaming on your services, including free and
ad-supported offers. Rentals and purchases are excluded. Availability is
checked for your selected country when you open the list and cached locally
for 24 hours. Large lists fill in gradually. For unmatched titles, right-click
the sidebar entry and choose **Identify…**.

Click the checkmark beside a title to move it to **Watched**. Use the return
arrow in **Watched** to restore it.

To import from Letterboxd:

1. Export your Letterboxd data.
2. Select **Import Letterboxd CSV…** under **Saved Titles**.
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

App analytics are off by default. Opt in under **Settings → General**.
The app uses TelemetryDeck and the website uses Umami.
See the [privacy policy](https://wianu.com/privacy-policy#app-analytics).

## Feature requests

Share ideas using the [feature request template](.github/ISSUE_TEMPLATE/feature-request.md).

## License

See [LICENSE](LICENSE).
