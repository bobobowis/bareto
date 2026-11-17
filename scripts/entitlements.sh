#!/bin/bash
# Prints the entitlements file that matches the signing identity.
# A self-signed certificate carries no Team ID, so the hardened runtime's library validation
# refuses to load the bundled Sparkle framework. Only that case switches validation off.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
case "$("$ROOT/scripts/signing-identity.sh")" in
  "Bareto Dev") echo "$ROOT/Resources/Bareto.dev.entitlements" ;;
  *) echo "$ROOT/Resources/Bareto.entitlements" ;;
esac
