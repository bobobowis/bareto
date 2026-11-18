# Bareto

A menu bar organizer for macOS. The **Shelf**, a small panel under Bareto's icon, and the
**Secondary Bar**, a strip under the menu bar, list all your menu bar items in groups you name and
open each from there. It can hide items behind a cover that looks like the empty bar. Bareto never
moves anything in the menu bar itself. It can also restyle the bar, switch looks as your situation changes, and add live items of your own.

The name is slang for a small bar, which is what the icon shows: a counter with a row of stools.

Status: Bareto used to take items out of the bar (hidden and always-hidden sections). That was
removed on 2026-11-18 because it could only be done by dragging items with a synthesized pointer,
which was unreliable (`DECISIONS.md` D26). Hiding came back the same day in another form: a cover
drawn over the items picked in Settings (D27). The cover was checked on a real menu bar in captures of
both displays; clicking the marker, the always-hidden marker and showing on hover have not been
confirmed by a person. Listing items and the Shelf's contents were checked on a
real macOS 27.2 menu bar. Clicking through the Shelf and the Secondary Bar, shortcuts and the
panels' keyboard handling have not yet been confirmed by a person. `PROGRESS.md` lists what was
verified and what was not.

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
| **Accessibility** (required) | Finding and opening other apps' menu bar items | Bareto can style the bar and run widgets, but cannot see or open items |
| **Screen Recording** (optional) | Live pictures of items in the Secondary Bar and the Command Bar; the cover over hidden items copies the bar's background | Each item is shown with its app's icon; the cover is a blur |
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
- **Groups:** Settings → Items and Groups. Add and name groups, then pick a group for each item, and
  a hotkey if you want one. Nothing in the menu bar changes when you do.
- **Hidden items:** Settings → Hidden Items. Set each item to Shown, Hidden or Always hidden. Hidden
  ones are covered where they stand, which leaves a gap; nothing is dragged. Click the `‹` marker Bareto
  adds to the bar (or use the hotkey, or rest the pointer on a cover) to show them; they are covered
  again after a while. Always-hidden ones stay covered even then; Option-click `‹` shows everything.
  Everything you ⌘-drag left of the marker yourself is hidden too. Hidden items stay in the Shelf and
  the Secondary Bar.
- **Secondary Bar:** Settings → Secondary Bar. The same items in the same groups, as a strip under
  the menu bar; ←/→ and Return work in it. It can open from a hotkey, when the pointer rests in the
  menu bar, or from the Bareto icon when the icon is not set to open the Shelf.
- **Command Bar:** search every item, the entries inside an item's menu (Tab), profiles, actions and
  clipboard history.
- **Profiles and triggers:** a profile is a look (bar style, Secondary Bar style, spacing). Pair one
  with a display setup, or let conditions such as battery, Wi-Fi, microphone or time of day switch
  profile for you.
- **Appearance:** glass, pills, outline, gradient or solid menu bar; spacing; spacers; groups.
- **Widgets:** CPU, GPU, memory, network, disk, battery, now playing, next event, clock, or a script.

### Known limits

- Bareto does not move menu bar items. To reorder, or to put items behind the marker, ⌘-drag them
  yourself; macOS decides what fits beside the notch.
- Covered items keep their place, so hiding frees no room and leaves gaps between the items that show. The cover is not shown in full-screen
  apps. If a covered item changes width by itself, the cover catches up at the next read of the bar.
- Run one copy only. A second copy quits at once.

## Controlling Bareto from outside

Links (`open "bareto://…"`):

```
bareto://profile/Focus              bareto://item/open?name=Dropbox
bareto://shelf                      bareto://focus?on=1
bareto://secondary-bar              bareto://settings?pane=shelf
bareto://command-bar                bareto://hidden
```

AppleScript:

```applescript
tell application "Bareto" to activate profile "Focus"
tell application "Bareto" to open item "Dropbox"
tell application "Bareto" to toggle shelf
tell application "Bareto" to list profiles
```

Shortcuts (Xcode builds): Switch Menu Bar Profile, Get Menu Bar Profiles, Open Menu Bar Item,
Show Bareto Shelf, Set Focus State.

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
`record`, `axpress`, `search`. They capture the screen or press items, so release builds ignore them.

`Bareto.app/Contents/MacOS/Bareto --diagnose` prints the same snapshot for a fresh process.

## Project layout

```
App/                 the app target's entry point and App Intents registration
BaretoKit/           Swift package with all code and tests
  Sources/BaretoKit/
    App/             launch, wiring, menu bar icon, diagnostics, updates
    MenuBar/         discovery, item identity, opening items, notch geometry
    Shelf/           the dropdown with groups, and opening items from it
    Curtain/         the cover over hidden items and its markers
    SecondaryBar/    the floating strip
    CommandBar/      search, clipboard history
    Automation/      conditions, trigger engine, live system monitors
    Profiles/        profiles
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
