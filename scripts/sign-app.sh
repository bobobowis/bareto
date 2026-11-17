#!/bin/bash
# Signs an app bundle inside-out with the hardened runtime.
set -euo pipefail

APP="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IDENTITY="$("$ROOT/scripts/signing-identity.sh")"

# Notarization requires a secure timestamp from Apple's server. The self-signed development
# identity cannot be notarized anyway, so it skips the network round trip.
if [ "$IDENTITY" = "Bareto Dev" ]; then
  TIMESTAMP=--timestamp=none
else
  TIMESTAMP=--timestamp
fi
SIGN=(codesign --force "$TIMESTAMP" --options runtime --sign "$IDENTITY")

FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
if [ -d "$FRAMEWORK" ]; then
  # Sparkle's helpers are separate code objects; each needs its own signature before the framework.
  for nested in \
    "$FRAMEWORK/Versions/B/XPCServices/Installer.xpc" \
    "$FRAMEWORK/Versions/B/XPCServices/Downloader.xpc" \
    "$FRAMEWORK/Versions/B/Autoupdate" \
    "$FRAMEWORK/Versions/B/Updater.app"; do
    [ -e "$nested" ] && "${SIGN[@]}" "$nested"
  done
  "${SIGN[@]}" "$FRAMEWORK"
fi
"${SIGN[@]}" --entitlements "$("$ROOT/scripts/entitlements.sh")" "$APP"
codesign --verify --deep --strict "$APP"
