#!/bin/bash

set -euo pipefail

cd "$(dirname "$0")/.."

build="$PWD/DerivedData/Demo"

xcodebuild -quiet -project Wianu.xcodeproj -scheme Wianu -configuration Debug \
    -derivedDataPath "$build" CODE_SIGNING_ALLOWED=NO \
    PRODUCT_BUNDLE_IDENTIFIER=timwehrle.Wianu.Demo \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG WIANU_DEMO' build

app="$build/Build/Products/Debug/Wianu.app"

ditto Assets/Demo "$app/Contents/Resources/Demo"

# Keep third-party icons in ignored build output. Never send browser cookies.
icons="$app/Contents/Resources/Demo/icons"

mkdir -p "$icons"

for host in www.netflix.com www.disneyplus.com tv.apple.com; do
    icon="$icons/$host.ico"
    if [[ ! -s "$icon" ]]; then
        if curl -q -fsSL --proto '=https' --max-time 8 "https://$host/favicon.ico" -o "$icon.tmp"; then
            mv "$icon.tmp" "$icon"
        else
            echo "No icon for $host. Using the globe placeholder." >&2
        fi
    fi
done

exec "$app/Contents/MacOS/Wianu"
