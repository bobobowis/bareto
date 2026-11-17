#!/bin/bash
# Prints the extra SwiftPM flags needed to build and test with Command Line Tools alone.
# With Xcode none of this is used. Two gaps in the Command Line Tools are covered:
#  1. No PreviewsMacros/SwiftUIMacros plugins. A stub plugin swallows `#Preview`, and the
#     newest pre-27 SDK is used because the macOS 27 SDK turns `@State` into a macro.
#  2. The Swift Testing macro plugin sits outside the default plugin search path.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CLT="$(xcode-select -p)"
STUB_DIR="$ROOT/BaretoKit/.build/clt-fallback"
STUB="$STUB_DIR/PreviewsMacrosStub"

if [ ! -x "$STUB" ] || [ "$ROOT/scripts/clt-fallback/PreviewsMacrosStub.swift" -nt "$STUB" ]; then
  mkdir -p "$STUB_DIR"
  swiftc -O "$ROOT/scripts/clt-fallback/PreviewsMacrosStub.swift" -o "$STUB" >&2
fi

SDK="$(ls -d "$CLT"/SDKs/MacOSX26*.sdk 2>/dev/null | sort -V | tail -1 || true)"
FLAGS=()
[ -n "$SDK" ] && FLAGS+=(--sdk "$SDK")
FLAGS+=(-Xswiftc -load-plugin-executable -Xswiftc "$STUB#PreviewsMacros")
FLAGS+=(-Xswiftc -plugin-path -Xswiftc "$CLT/usr/lib/swift/host/plugins/testing")
printf '%s\n' "${FLAGS[@]}"
