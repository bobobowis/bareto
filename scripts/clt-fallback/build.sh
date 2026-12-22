#!/bin/bash
# Builds Bareto.app with SwiftPM when Xcode is not installed, then assembles and signs the bundle.
set -euo pipefail

case "${1:-Debug}" in
  Debug) CONFIG=Debug SWIFT_CONFIG=debug ;;
  Release) CONFIG=Release SWIFT_CONFIG=release ;;
  *) echo "usage: build.sh Debug|Release" >&2; exit 2 ;;
esac
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

FLAGS=()
while IFS= read -r flag; do FLAGS+=("$flag"); done < <("$ROOT/scripts/clt-fallback/flags.sh")
FLAGS+=(-Xlinker -rpath -Xlinker "@executable_path/../Frameworks")

cd "$ROOT/BaretoKit"
swift build -c "$SWIFT_CONFIG" --product BaretoExec "${FLAGS[@]}"
BIN="$(swift build -c "$SWIFT_CONFIG" --show-bin-path "${FLAGS[@]}")"

# The bundle is assembled in a fresh temporary folder, then mirrored into place, so no stale
# file survives. The system clears the temporary folder on its own.
cd "$ROOT"
mkdir -p "build/$CONFIG/Bareto.app"
STAGE="$(mktemp -d)"
APP="$STAGE/Bareto.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN/BaretoExec" "$APP/Contents/MacOS/Bareto"
# project.yml holds the version; Xcode fills these placeholders in itself.
MARKETING_VERSION="$(sed -n 's/^ *MARKETING_VERSION: *//p' project.yml | head -1)"
CURRENT_PROJECT_VERSION="$(sed -n 's/^ *CURRENT_PROJECT_VERSION: *//p' project.yml | head -1)"
sed -e "s/\$(MARKETING_VERSION)/$MARKETING_VERSION/" -e "s/\$(CURRENT_PROJECT_VERSION)/$CURRENT_PROJECT_VERSION/" \
  Resources/Info.plist >"$APP/Contents/Info.plist"
for resource in Resources/*; do
  case "$(basename "$resource")" in
    Info.plist | *.entitlements) ;;
    *) cp -R "$resource" "$APP/Contents/Resources/" ;;
  esac
done
for bundle in "$BIN"/*.bundle; do
  [ -e "$bundle" ] && cp -R "$bundle" "$APP/Contents/Resources/"
done
SPARKLE="$(find "$BIN" -maxdepth 2 -name Sparkle.framework -print -quit)"
[ -n "$SPARKLE" ] && cp -R "$SPARKLE" "$APP/Contents/Frameworks/"

./scripts/sign-app.sh "$APP"

rsync -a --delete "$APP/" "build/$CONFIG/Bareto.app/"
codesign --verify --deep --strict "build/$CONFIG/Bareto.app"
echo "Built build/$CONFIG/Bareto.app"
