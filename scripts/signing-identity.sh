#!/bin/bash
# Prints the signing identity to use: a real Apple Development certificate when one exists,
# otherwise the self-signed "Bareto Dev" identity from scripts/setup-signing.sh.
set -euo pipefail

if [ -n "${BARETO_SIGN_IDENTITY:-}" ]; then
  echo "$BARETO_SIGN_IDENTITY"
  exit 0
fi
APPLE_DEV="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)"
echo "${APPLE_DEV:-Bareto Dev}"
