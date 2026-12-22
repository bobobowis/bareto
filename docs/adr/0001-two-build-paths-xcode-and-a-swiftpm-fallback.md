# ADR 1: Two build paths: Xcode (intended) and a SwiftPM fallback (in use today)

**Finding.** This Mac has no Xcode, only Command Line Tools 27.2. `xcodebuild` refuses to run.

**Decision.** `make build|test|run|release` use `xcodegen` + `xcodebuild` when Xcode is present.
Without it they fall back to `swift build` plus `scripts/clt-fallback/build.sh`, which assembles and
signs `Bareto.app` by hand. All code lives in the `BaretoKit` Swift package so both paths compile the
same sources; the app target is a three-line `main.swift` (`App/` for Xcode, mirrored in
`BaretoKit/Sources/BaretoExec/` for the fallback).

**Cost.** The Xcode path (`project.yml`, the `xcodebuild` lines in the Makefile) is written but
**unverified** until Xcode is installed. The fallback needs three workarounds for gaps in the
Command Line Tools:

- No `PreviewsMacros` plugin, so KeyboardShortcuts (`#Preview` blocks) does not compile. A stub
  compiler plugin (`scripts/clt-fallback/PreviewsMacrosStub.swift`) expands every preview to nothing.
- The macOS 27 SDK turns SwiftUI's `@State` into a macro whose plugin is also missing. The fallback
  compiles against the newest bundled pre-27 SDK (`MacOSX26.5.sdk`).
- The Swift Testing macro plugin is outside the default plugin path; the fallback adds it.

App Intents metadata is extracted by an Xcode build step, so Shortcuts/Siri integration (M8) can only
be verified with an Xcode build.
