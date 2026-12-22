# Wianu screenshot library

From the repository root, run `bash Scripts/demo.sh` on macOS with Xcode.
The script builds a separate Debug app under DerivedData/Demo and copies the
fixture into that build only. Quit with Command-Q. Rerun after changing artwork.

The window uses Wianu’s Home and sidebar views. The sidebar is for display.
Each launch starts with temporary sites and watchlist files, fictional Continue
Watching progress and a local movie session. No sign-in or API key is needed.
The first five entries in movies.json appear in Weekly. All six are saved.
Keep the first pick selected for the wide artwork. Other picks have posters only.

Edit sites.json to reorder services or change their queues. Each movieID points
to movies.json. A progress value of 0.68 displays 68%. Keep playback paths in
the format expected by each service. The demo never opens these paths.
Rerun the script after editing. Add Site and playback are display-only.

The launcher fetches the public Netflix, Disney+ and Apple TV favicons over
HTTPS when missing and stores them only in the ignored demo build. Offline,
missing icons appear as globes. The names and icons belong to the services
and are separate from the generated artwork. For public screenshots, use a
caption such as “Demo library with fictional titles and viewing progress.
Service listings do not indicate actual availability.”

For a window capture, try 1440 × 860, move the cursor away from the cards,
then press Shift-Command-4, Space and Option-click the window to omit the shadow.
Check the edges and title bar before sharing. Label the library as fictional.

The six posters and the opening landscape were generated with OpenAI image
generation for this demo from text descriptions in December 2026. No source
posters or actor photographs were supplied. The stories, dates and negative IDs
are invented. Titles can coincide with existing works. Keep these notes with
the artwork and review for unintended resemblance before public use.
