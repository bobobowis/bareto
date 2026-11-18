# Bareto

A menu bar organizer for macOS. The **Shelf**, a small panel under Bareto's icon, holds all your
menu bar items in groups you name, and opens each from there. Optionally Bareto also takes items
out of the bar. It can restyle the bar, switch layouts as your situation changes, and add live
items of your own.

The name is slang for a small bar, which is what the icon shows: a counter with a row of stools.

Status: every milestone in `SPEC.md` is built, and the Shelf was added on top. Hiding, moving and
listing items were checked on a real macOS 27.2 menu bar. Clicking through the Shelf, shortcuts and
the panels' keyboard handling have not yet been confirmed by a person. `PROGRESS.md` lists exactly
what was verified, what was not, and what is still needed. Read it before relying on a feature.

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

`make install` is how to get the copy that Finder, Spotlight and launchers find. `make run` starts
the copy in the build folder, which they do not list. Bareto has no Dock icon either way: look for
the counter-and-stools icon in the menu bar.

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

- **Shelf:** click the Bareto icon. Every menu bar item of your other apps is there as an app icon,
  group by group. Click an icon to get that item's own menu, or its window if it has no menu. This
  also reaches items macOS has pushed into its own `«` because the bar is full. Right-click the Bareto
  icon for Bareto's own menu.
- **Groups:** Settings → Items and Groups. Add and name groups, then pick a group for each item.
  Nothing in the menu bar changes when you do.
- **Taking items out of the bar (optional, off by default):** the "Advanced" switch in the same
  pane. With it on, each item's picker also offers Menu bar and Hidden, and Bareto moves hidden and
  grouped items out of the bar by dragging them, since macOS offers no other way. It waits until you
  have let go of the mouse and keyboard, the pointer then moves by itself for a second, and it can
  fail. The Shelf then lists only what is out of the bar. Reveal, the Secondary Bar, layouts in
  profiles and show/hide triggers only do something with this on.
- **Secondary Bar:** a strip under the menu bar holding the hidden items; ←/→ and Return work in it.
- **Command Bar:** search every item, the entries inside an item's menu (Tab), profiles, actions and
  clipboard history.
- **Profiles and triggers:** save layouts, pair them with a display setup, and let conditions such
  as battery, Wi-Fi, microphone or time of day switch things for you.
- **Appearance:** glass, pills, outline, gradient or solid menu bar; spacing; spacers; groups.
- **Widgets:** CPU, GPU, memory, network, disk, battery, now playing, next event, clock, or a script.

### Known limits on macOS 27

These apply when "take items out of the bar" is on:

- Bringing hidden items back *into the bar* is not smooth: they slide, and the system's own `«`
  marker can show. That is why the Shelf is the default. What was tried and why it cannot be
  better yet is in `DECISIONS.md` (D21–D23).
- Hidden items are visible for about a second after Bareto launches (D18).
- Moving an item is done with a synthesized ⌘-drag. It fails if you move the mouse meanwhile, so
  Bareto waits for a quiet moment and gives up after twelve seconds.
- Run one copy only. A second copy quits at once.

## Controlling Bareto from outside

Links (`open "bareto://…"`):

```
bareto://profile/Focus              bareto://item/show?name=Dropbox
bareto://reveal                     bareto://item/hide?name=Dropbox
bareto://hide                       bareto://item/toggle?name=Dropbox
bareto://toggle                     bareto://item/open?name=Dropbox
bareto://secondary-bar              bareto://focus?on=1
bareto://command-bar                bareto://settings?pane=shelf
bareto://shelf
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
| Settings, including Shelf groups | `~/Library/Application Support/Bareto/config.json` (versioned; older files are upgraded on load, unreadable ones are set aside, never overwritten) |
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

Debug builds (`make run`) take a few more, for measuring how the system treats the bar: `capture`,
`record`, `tune`, `move`, `divider`, `arrange`, `axpress`, `search`. They capture the screen or move items,
so release builds ignore them.

`Bareto.app/Contents/MacOS/Bareto --diagnose` prints the same snapshot for a fresh process.

## Project layout

```
App/                 the app target's entry point and App Intents registration
BaretoKit/           Swift package with all code and tests
  Sources/BaretoKit/
    App/             launch, wiring, menu bar icon, diagnostics, updates
    MenuBar/         discovery, sections, dividers, reveal, moving, notch, activation
    Shelf/           the dropdown with groups, and opening items from it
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
