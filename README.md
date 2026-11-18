# Bareto

A menu bar manager for macOS. Decide which menu bar items stay in view, which wait out of sight, and
bring any of them back with a click or a key. Bareto also restyles the bar, switches layouts by
itself as your situation changes, and lets you add your own live items.

Status: every milestone in `SPEC.md` is built. Hiding, revealing and rearranging were checked on a
real macOS 27.2 menu bar; clicks, shortcuts and the panels' keyboard handling have not yet been tried
by a person. `PROGRESS.md` lists exactly what was verified, what was not, and what is still needed.
Read it before relying on a feature.

## Requirements

- macOS 14 or later. Developed and tested on macOS 27.2.
- Xcode is the intended toolchain. Without it the Makefile falls back to SwiftPM with the Command
  Line Tools (`xcode-select --install`); see "Building without Xcode".
- Homebrew packages: `brew install xcodegen` (and nothing else).

## Build and run

```sh
make build     # builds build/Debug/Bareto.app, signed
make test      # runs the test suite
make run       # builds, then launches the app
make lint      # swift-format in strict mode
make format    # rewrites sources in place
make release   # Release build plus build/Bareto-<version>.dmg
make install   # Release build copied to /Applications and started
make clean     # removes build output
```

The first `make build` creates a signing identity (see "Signing"). No Xcode window is ever needed.

## Permissions

Bareto asks for these in its welcome window and under Settings → General.

| Permission | Why | Without it |
|---|---|---|
| **Accessibility** (required) | Finding, moving and clicking other apps' menu bar items | Bareto can reveal and hide its own sections, style the bar and run widgets, but cannot see or act on items |
| **Screen Recording** (optional) | Live pictures of items in Settings, the Secondary Bar and the Command Bar | Each item is shown with its app's icon |
| Location (asked on first use) | Reading the Wi-Fi network name for Wi-Fi triggers; location triggers | Those conditions never hold |
| Calendar (asked on first use) | The "next event" widget | The widget shows a dash |
| Automation (asked by macOS) | Other apps scripting Bareto through AppleScript | AppleScript commands are refused |

To grant the first two: System Settings → Privacy & Security → Accessibility (or Screen & System
Audio Recording) → switch **Bareto** on. Bareto notices an Accessibility grant on its own; quit and
reopen it after granting Screen Recording.

Grants survive rebuilds because every build is signed with the same identity.

## Signing

Permission grants are tied to the code signature, so builds must be signed consistently.

- With an **Apple Development** certificate in your keychain, the build uses it.
- Otherwise `scripts/setup-signing.sh` creates a self-signed identity called **Bareto Dev** in its own
  keychain (`~/Library/Keychains/bareto-dev.keychain-db`). Your login keychain is not touched and no
  password prompt appears.
- Set `BARETO_SIGN_IDENTITY` to force a specific identity.

Self-signed builds carry one extra entitlement (library validation off) because a certificate without
a Team ID cannot otherwise load the bundled Sparkle framework. Builds signed with a real team identity
do not.

## Releasing

```sh
BARETO_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
BARETO_NOTARY_PROFILE="your-notarytool-profile" \
BARETO_FEED_URL="https://example.com/appcast.xml" \
BARETO_ED_PUBLIC_KEY="…" \
BARETO_LICENSE_PUBLIC_KEY="…" \
make release
```

`make release` always produces a signed DMG and prints a notarization readiness report. It submits to
Apple and staples the ticket only when `BARETO_NOTARY_PROFILE` is set and the report is clean, which
needs a Developer ID certificate. Create the profile once with
`xcrun notarytool store-credentials`. The feed and key variables are optional: without them the build
never checks for updates and enforces no license.

## Building without Xcode

`make` detects a missing Xcode and builds with SwiftPM instead (`scripts/clt-fallback/`). The result
is the same app from the same sources, with one difference: **Shortcuts and Siri actions do not
appear**, because the step that publishes them to the system exists only in Xcode builds. Details
and the three workarounds involved are in `DECISIONS.md` (D1).

## Using Bareto

- **Hide items:** hold ⌘ and drag a menu bar item to the left of Bareto's `‹` marker. Items left of
  the second, fainter marker are always hidden. Or use Settings → Menu Bar Layout.
- **Reveal:** click the Bareto icon, press your shortcut, or (if switched on) rest or scroll the
  pointer in the menu bar. Right-click the icon for its menu.
- **Shelf:** click the Bareto icon for a panel with everything you keep out of the menu bar, in your own
  groups. Click an icon there to open that item. Choose what goes where in Settings → Items and Groups.
- **Secondary Bar:** a strip under the menu bar holding the hidden items; ←/→ and Return work in it.
- **Command Bar:** search every item, the entries inside an item's menu (Tab), profiles, actions and
  clipboard history.
- **Profiles and triggers:** save layouts, pair them with a display setup, and let conditions such
  as battery, Wi-Fi, microphone or time of day switch things for you.
- **Appearance:** glass, pills, outline, gradient or solid menu bar; spacing; spacers; groups.
- **Widgets:** CPU, GPU, memory, network, disk, battery, now playing, next event, clock, or a script.

On macOS 27 items are hidden by making them overflow, so the system's own `«` marker appears in the
bar while anything is hidden, and hidden items stay visible for about a second after Bareto launches.
See `DECISIONS.md` (D7, D18).

## Controlling Bareto from outside

Links (`open "bareto://…"`):

```
bareto://profile/Focus              bareto://item/show?name=Dropbox
bareto://reveal                     bareto://item/hide?name=Dropbox
bareto://hide                       bareto://item/toggle?name=Dropbox
bareto://toggle                     bareto://item/open?name=Dropbox
bareto://secondary-bar              bareto://focus?on=1
bareto://command-bar                bareto://settings?pane=layout
```

AppleScript:

```applescript
tell application "Bareto" to activate profile "Focus"
tell application "Bareto" to open item "Dropbox"
tell application "Bareto" to list profiles
```

Shortcuts (Xcode builds): Switch Menu Bar Profile, Get Menu Bar Profiles, Change Menu Bar Item,
Reveal Hidden Menu Bar Items, Set Focus State.

## Where things are kept

| What | Where |
|---|---|
| Settings | `~/Library/Application Support/Bareto/config.json` (versioned; older files are upgraded on load, unreadable ones are set aside, never overwritten) |
| Hotkeys, license, first-launch date | the app's UserDefaults (`dev.bareto.Bareto`) |
| Crash and hang reports | `~/Library/Logs/Bareto/` (never sent anywhere) |
| Clipboard history | memory only; erased when Bareto quits |
| Menu bar spacing | a macOS-wide default; set it back to Default in Settings → Spacing before removing Bareto |

## Verifying from the terminal

These links are aids for checking the app without looking at it:

```sh
open "bareto://diagnose"        # writes ~/Library/Application Support/Bareto/diagnostics.json
open "bareto://diagnose?ax=1"   # also dumps the raw accessibility trees to ax-dump.json
open "bareto://snapshot"        # renders Bareto's own windows to snapshots/*.png
```

`Bareto.app/Contents/MacOS/Bareto --diagnose` prints the same snapshot for a fresh process.

## Project layout

```
App/                 the app target's entry point and App Intents registration
BaretoKit/           Swift package with all code and tests
  Sources/BaretoKit/
    App/             launch, wiring, menu bar icon, diagnostics, updates
    MenuBar/         discovery, sections, dividers, reveal, moving, notch, activation
    SecondaryBar/    the floating strip
    CommandBar/      search, clipboard history
    Automation/      conditions, trigger engine, live system monitors
    Profiles/        layouts and profiles
    Styling/         styles, overlay windows, spacing
    Widgets/         data sources, templates, status items
    Integrations/    links, AppleScript, App Intents
    Licensing/       offline signed licenses
    Persistence/     config, migrations
    Settings/        the settings panes
    System/          thin wrappers over system APIs, each with a fake for tests
Resources/           Info.plist, entitlements, scripting dictionary, icon
scripts/             signing, packaging, icon, SwiftPM fallback
project.yml          XcodeGen project definition
```

Further reading: `SPEC.md` (what to build), `DECISIONS.md` (where and why the build departs from it),
`PROGRESS.md` (what is verified), `THIRD_PARTY.md` (dependencies).
