#!/bin/bash
# Packages a built Bareto.app into a signed disk image and, when credentials are given,
# notarizes and staples it.
#
# Optional environment:
#   BARETO_FEED_URL            https appcast address; with BARETO_ED_PUBLIC_KEY it switches updates on
#   BARETO_ED_PUBLIC_KEY       Sparkle EdDSA public key
#   BARETO_LICENSE_PUBLIC_KEY  base64 Ed25519 key; switches license checking on
#   BARETO_SIGN_IDENTITY       a "Developer ID Application: …" identity (required for notarization)
#   BARETO_NOTARY_PROFILE      a notarytool keychain profile (xcrun notarytool store-credentials)
set -euo pipefail

APP="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PLIST="$APP/Contents/Info.plist"
IDENTITY="$("$ROOT/scripts/signing-identity.sh")"

set_key() {
  /usr/libexec/PlistBuddy -c "Delete :$1" "$PLIST" >/dev/null 2>&1 || true
  /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PLIST"
}
if [ -n "${BARETO_FEED_URL:-}" ] && [ -n "${BARETO_ED_PUBLIC_KEY:-}" ]; then
  set_key SUFeedURL "$BARETO_FEED_URL"
  set_key SUPublicEDKey "$BARETO_ED_PUBLIC_KEY"
fi
if [ -n "${BARETO_LICENSE_PUBLIC_KEY:-}" ]; then
  set_key BaretoLicensePublicKey "$BARETO_LICENSE_PUBLIC_KEY"
fi
# Info.plist is part of the signed bundle, so the app is signed again after any change to it.
"$ROOT/scripts/sign-app.sh" "$APP"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
DMG="$ROOT/build/Bareto-$VERSION.dmg"
STAGE="$(mktemp -d)"
rsync -a "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "Bareto $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG"

if [ "$IDENTITY" = "Bareto Dev" ]; then
  codesign --force --timestamp=none --sign "$IDENTITY" "$DMG"
else
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"
fi
hdiutil verify -quiet "$DMG"
echo "Built $DMG"

echo "Notarization readiness:"
READY=yes
check() {
  if [ "$2" = ok ]; then echo "  ok    $1"; else echo "  FAIL  $1"; READY=no; fi
}
DETAILS="$(codesign -dvv "$APP" 2>&1)"
check "hardened runtime" "$(grep -q 'flags=.*runtime' <<<"$DETAILS" && echo ok || echo no)"
check "Developer ID signature (have: $IDENTITY)" "$(grep -q '^Authority=Developer ID Application' <<<"$DETAILS" && echo ok || echo no)"
check "secure timestamp" "$(grep -q '^Timestamp=' <<<"$DETAILS" && echo ok || echo no)"
ENTITLEMENTS="$(codesign -d --entitlements - "$APP" 2>/dev/null || true)"
check "no debugging entitlement" "$(grep -q 'get-task-allow' <<<"$ENTITLEMENTS" && echo no || echo ok)"
check "library validation on" "$(grep -q 'disable-library-validation' <<<"$ENTITLEMENTS" && echo no || echo ok)"

if [ -z "${BARETO_NOTARY_PROFILE:-}" ]; then
  echo "Not submitted for notarization: BARETO_NOTARY_PROFILE is not set."
  exit 0
fi
if [ "$READY" != yes ]; then
  echo "Not submitted for notarization: the checks above must pass first." >&2
  exit 1
fi
xcrun notarytool submit "$DMG" --keychain-profile "$BARETO_NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"
echo "Notarized and stapled $DMG"
