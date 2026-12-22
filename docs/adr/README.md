# Architecture decision records

Where and why Bareto departs from [the original spec](../spec.md), newest last. Each record says
what was decided, why, and what it costs. Later records can undo earlier ones (for example, ADR 26
removed hiding and ADR 27 brought it back as a cover); the code follows the latest. Comments in the
source cite them as `D<n>`.

| # | Decision |
|---|---|
| 1 | [Two build paths: Xcode (intended) and a SwiftPM fallback (in use today)](0001-two-build-paths-xcode-and-a-swiftpm-fallback.md) |
| 2 | [Swift Testing instead of XCTest](0002-swift-testing-instead-of-xctest.md) |
| 3 | [Self-signed "Bareto Dev" identity in its own keychain](0003-self-signed-bareto-dev-identity-in-its-own-keychain.md) |
| 4 | [macOS 27 has no per-item status windows (changes SPEC §3.4 "Item discovery")](0004-macos-27-has-no-per-item-status-windows.md) |
| 7 | [Hiding on macOS 27 works by overflow, not by pushing off-screen (changes SPEC §3.4 "Hide/reveal")](0007-hiding-on-macos-27-works-by-overflow-not-by-pushing-off-scre.md) |
| 8 | [Moving items on macOS 27: the spec's ⌘-drag works (SPEC §3.4 "Reordering")](0008-moving-items-on-macos-27-the-spec-s-drag-works.md) |
| 9 | ["Swap shown and hidden" moves items instead of toggling a divider (SPEC §2.7)](0009-swap-shown-and-hidden-moves-items-instead-of-toggling-a-divi.md) |
| 10 | [Pointer monitors are installed on demand](0010-pointer-monitors-are-installed-on-demand.md) |
| 11 | [Clipboard history: text only, memory only, off by default (narrows SPEC §3.4)](0011-clipboard-history-text-only-memory-only-off-by-default.md) |
| 12 | [Hotkeys are stored by KeyboardShortcuts, not in config.json (narrows SPEC §3.5)](0012-hotkeys-are-stored-by-keyboardshortcuts-not-in-config-json.md) |
| 13 | [Widgets sample on timers](0013-widgets-sample-on-timers.md) |
| 14 | [Licensing and updates are inert unless a release configures them](0014-licensing-and-updates-are-inert-unless-a-release-configures.md) |
| 15 | ["Show for updates" reveals the section, and notices changes late (narrows SPEC §2.1)](0015-show-for-updates-reveals-the-section-and-notices-changes-lat.md) |
| 16 | [Crash reports use MetricKit and stay local](0016-crash-reports-use-metrickit-and-stay-local.md) |
| 17 | [Verification-only links](0017-verification-only-links.md) |
| 18 | [Hidden items are remembered, and read once at launch (changes SPEC §3.4 "Item discovery")](0018-hidden-items-are-remembered-and-read-once-at-launch.md) |
| 19 | [Accessibility reads are bounded per app](0019-accessibility-reads-are-bounded-per-app.md) |
| 20 | [Item names](0020-item-names.md) |
| 21 | [Findings from the owner's first hands-on session (2026-11-18)](0021-findings-from-the-owner-s-first-hands-on-session.md) |
| 22 | [Findings from the second recording (2026-11-18)](0022-findings-from-the-second-recording.md) |
| 23 | [Instant hiding without `«`: works within a session, not across a relaunch (parked)](0023-instant-hiding-without-works-within-a-session-not-across-a-r.md) |
| 24 | [The Shelf: a dropdown instead of revealing in the bar (addition to SPEC §2.3)](0024-the-shelf-a-dropdown-instead-of-revealing-in-the-bar.md) |
| 25 | [By default Bareto no longer hides anything (changes SPEC §2.1)](0025-by-default-bareto-no-longer-hides-anything.md) |
| 26 | [Hiding is removed altogether (changes SPEC §2.1, §2.2, §3.4 and M1, M2, M5)](0026-hiding-is-removed-altogether.md) |
| 27 | [Hiding comes back as a cover (addition to SPEC §2.1)](0027-hiding-comes-back-as-a-cover.md) |
| 5 | [Diagnostics hook for terminal verification](0005-diagnostics-hook-for-terminal-verification.md) |
| 6 | [Permission polling only while a permission screen is visible](0006-permission-polling-only-while-a-permission-screen-is-visible.md) |
| 28 | [No pills style](0028-no-pills-style.md) |
| 29 | [No Command Bar, no Secondary Bar switch (changes SPEC §2.3, M4)](0029-no-command-bar-no-secondary-bar-switch.md) |
| 30 | [Settings audit (2026-12-21)](0030-settings-audit.md) |
