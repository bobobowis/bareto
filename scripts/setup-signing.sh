#!/bin/bash
# Creates a stable self-signed code-signing identity in a dedicated keychain.
# TCC (Accessibility, Screen Recording) keys grants on the signing certificate,
# so an ad-hoc signature would reset every grant on each rebuild.
set -euo pipefail

IDENTITY="${BARETO_SIGN_IDENTITY:-Bareto Dev}"
KEYCHAIN="$HOME/Library/Keychains/bareto-dev.keychain-db"
# Throwaway password: the keychain holds only this local, self-signed dev certificate.
KEYCHAIN_PASSWORD="bareto-dev"

if security find-identity -p codesigning "$KEYCHAIN" 2>/dev/null | grep -q "\"$IDENTITY\""; then
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  echo "Signing identity '$IDENTITY' already present."
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -subj "/CN=$IDENTITY" \
  -addext "basicConstraints=critical,CA:false" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null

# -legacy: `security import` cannot read the AES-256 PKCS#12 that OpenSSL 3 writes by default.
if ! openssl pkcs12 -export -legacy -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
  -name "$IDENTITY" -out "$WORK/identity.p12" -passout "pass:$KEYCHAIN_PASSWORD" 2>/dev/null; then
  openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$IDENTITY" -out "$WORK/identity.p12" -passout "pass:$KEYCHAIN_PASSWORD"
fi

[ -f "$KEYCHAIN" ] || security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$KEYCHAIN_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null

EXISTING="$(security list-keychains -d user | sed -e 's/^[[:space:]]*"//' -e 's/"$//')"
if ! grep -qF "$KEYCHAIN" <<<"$EXISTING"; then
  # shellcheck disable=SC2086
  IFS=$'\n' security list-keychains -d user -s $EXISTING "$KEYCHAIN"
fi

echo "Created signing identity '$IDENTITY' in $KEYCHAIN"
