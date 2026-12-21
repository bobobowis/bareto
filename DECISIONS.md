# Decisions and departures from SPEC.md

Newest last. Each entry: what, why, and what it costs.

## D1. Two build paths: Xcode (intended) and a SwiftPM fallback (in use today)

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

## D2. Swift Testing instead of XCTest

Command Line Tools ship no XCTest. Swift Testing works on both build paths, so all tests use it.

## D3. Self-signed "Bareto Dev" identity in its own keychain

No Apple Development certificate exists on this Mac. `scripts/setup-signing.sh` creates a self-signed
code-signing certificate in `~/Library/Keychains/bareto-dev.keychain-db` (a dedicated keychain with a
throwaway password, so no keychain prompt ever appears and the login keychain is untouched). The
designated requirement is `identifier "dev.bareto.Bareto" and certificate leaf = H"…"`, which is
stable across rebuilds, so permission grants persist. `scripts/signing-identity.sh` prefers a real
Apple Development identity when one appears.

A self-signed certificate has no Team ID, so the hardened runtime's library validation refuses to
load the bundled Sparkle framework. Self-signed builds therefore use `Resources/Bareto.dev.entitlements`,
which adds `com.apple.security.cs.disable-library-validation`. Builds signed with a real team
identity use `Resources/Bareto.entitlements` and keep library validation on.

## D4. macOS 27 has no per-item status windows (changes SPEC §3.4 "Item discovery")

**Finding (macOS 27.2, build 26B123).** `CGWindowListCopyWindowInfo` returns no windows at layer 25.
The whole menu bar is one layer-24 window per display owned by a `MenuBarAgent` process (plus a
`Window Server` "Menubar" window). Status items no longer have their own windows.

**Consequence.** The window-list half of discovery in SPEC §3.4 cannot work here, and per-item
screenshots by window ID (SPEC §2.12) cannot either. Discovery must go through the Accessibility API,
and live images must be cropped from a capture of the menu bar by item frame. On macOS 14–26 the
window list still works and stays as a second source behind the same protocol.

**Measured here.** A status item's in-process window is only a placeholder on macOS 27: four test
items all reported the same right edge (x = 907) whatever their order, and widening one to 10 000 pt
moved none of the others. Real positions can only be read through Accessibility or a screen capture.

## D7. Hiding on macOS 27 works by overflow, not by pushing off-screen (changes SPEC §3.4 "Hide/reveal")

**Finding.** The "divider of length 10 000" technique does nothing on macOS 27. Reports from other
menu bar managers that have already adapted (Hidden Bar PR #400, IceMelt PR #46 and issue #47) agree on
the new rules; they are recorded here as *reported, not yet reproduced on this Mac* because reproducing
them needs the Accessibility grant:

- `MenuBarAgent` discards a status item whose width reaches half the display width
  (on a 1728 pt display 848 pt hides, 849 pt does not: 848 + 16 = 1728 / 2).
- Items that no longer fit move into the system's own `«` overflow chevron, leading (left) side
  first: the first item that does not fit and everything left of it overflow together.
- A divider only displaces its neighbours when it grows in small steps (10–40 pt work, 100 pt does not).
- One status item has one length on every display, while the limit is per display.

**Measured on 27.2 (2026-11-18), replacing the reports above where they differ.**

- Items overflow leftmost first, until the rest fit. One capped divider does nothing on a 2560 pt display:
  everything still fits.
- An item too wide to be placed takes everything left of it out of the system's tree altogether; such items
  are not even listed as overflowed. Hidden items therefore vanish for Bareto too (D18).
- Growing in 40 pt steps works. Whether a single jump works was not tried.
- Each status item gets 16 pt of chrome: a 1 pt item occupies 17 pt.
- A status item made invisible (`isVisible = false`) keeps its place, across relaunches too.
- An item dropped next to a divider lands directly beside it, on the near side of any invisible neighbours.
- The system `«` chevron appears whenever something has overflowed, including Bareto's own fillers.

**Decision.** Two hiding strategies behind one protocol (`HidingStrategy`, `SectionDividing`):

- `pushOffScreen` (macOS 14–26): the spec's technique, length 10 000. **Cannot be tested on this Mac.**
- `overflow` (macOS 27+): the hidden divider widens to `narrowest display width / 2 − 16`, in 40 pt
  steps one frame apart, so the items left of it stop fitting and overflow. Revealing narrows it to
  12 pt in a single step, which keeps reveal fast.

Each divider has **fillers** directly on its left: status items with no content that widen with it, enough
that the group is wider than the widest display (three per divider for 1512 + 2560). Surplus width is harmless,
the surplus fillers overflow themselves. At rest the fillers are invisible, so they leave no gap. With both
sections empty nothing is widened at all.

Because a dropped item lands between a divider and its fillers, the arrangement is put back in canonical order
(section items, fillers, divider) before hiding whenever the hidden sections changed since last time
(`LayoutCoordinator.normalize`). That costs one visible pass of drags after the user rearranges by hand.

**Cost.** The system `«` chevron shows while anything is hidden. Hiding is slower than revealing: it reads the
bar first. Untested: a single display, where one filler is exactly half the display wide.

Sources: https://github.com/dwarvesf/hidden/pull/400, https://github.com/pnikolaidis/icemelt/pull/46,
https://github.com/pnikolaidis/icemelt/issues/47.

## D8. Moving items on macOS 27: the spec's ⌘-drag works (SPEC §3.4 "Reordering")

**Resolved 2026-11-18.** Path 1 below works on 27.2 for Bareto's own items and for other apps' items; the
alternatives were not needed. Two limits found: Apple's own items at the right end do not move, and an item
dropped among them cannot always be moved back, so Bareto never places anything there.

Original entry:

The spec's synthesized ⌘-drag is implemented (`DragGesture`, `DragItemMover`) with verification and
retry after each drag (`LayoutCoordinator`). Whether `MenuBarAgent` honours synthetic drags is
unknown: IceMelt PR #46 says it does not, IceMelt issue #47 suggests a HID-level drag with
accessibility frames may. To try, in order, once Accessibility is granted:

1. The current path: events posted at the HID tap with the ⌘ flag, frames from the agent's tree.
2. Slower drags with more intermediate points and a held ⌘ key-down event before the mouse-down.
3. Moving only Bareto's own dividers instead of other apps' items (a divider is our own status item;
   dragging one item across N others replaces N drags and may be accepted where foreign items are not).
4. Fall back to guided manual arrangement: the Layout pane already explains the native ⌘-drag.

No private API (`MenuBarClientCore`) is used; other tools report Apple can break those in a point update.

## D9. "Swap shown and hidden" moves items instead of toggling a divider (SPEC §2.7)

A divider can only hide what is on its left, and the hidden section is left of the shown one, so no
divider state shows the hidden set while hiding the shown set. The swap therefore applies a layout with
the two sections exchanged (Bareto's own icon stays shown) and remembers the original to undo it. It is
as slow as moving the items and depends on D8.

## D10. Pointer monitors are installed on demand

Hover and scroll reveal need global pointer monitors. Movement is monitored only while a hover option
is on or something is revealed; with the defaults an idle Bareto receives no pointer events at all.

## D11. Clipboard history: text only, memory only, off by default (narrows SPEC §3.4)

The spec stores text, images and files and makes encryption at rest optional. Bareto keeps text only,
in memory only, and starts with the feature off. Nothing sensitive is ever written to disk, which
removes the need for encryption, and the history is gone on quit. Content flagged with the
nspasteboard.org concealed/transient markers is skipped. Images and files can be added later.

## D12. Hotkeys are stored by KeyboardShortcuts, not in config.json (narrows SPEC §3.5)

The spec's data model carries `hotkey` fields on items and profiles. KeyboardShortcuts already
persists each recorded shortcut in UserDefaults, so the config does not duplicate them. Cost: an
exported config file does not carry hotkeys.

## D13. Widgets sample on timers

A widget is a live readout, so it re-reads its source every N seconds (minimum 1 s, per widget). This is
the feature, not background polling: with no widgets configured no timer exists. Six widgets, two at 1 s,
cost 1.6% CPU here. Now Playing is event-driven (notifications from Music and Spotify).

## D14. Licensing and updates are inert unless a release configures them

The spec lists licensing as skippable for an MVP and names no vendor. Bareto has an offline verifier
(Ed25519 signature over a small JSON payload, 28-day trial) and Sparkle wired in, but both stay off unless
`make release` is given keys: no public license key means nothing is enforced, and no feed address plus
signing key means the app never contacts a server. Even when enforced, an ended trial only shows in About;
no feature is switched off, because the business rules are the owner's call.

The made-up feed address that an early Info.plist carried was removed: a shipped app must not poll a
domain nobody controls.

## D15. "Show for updates" reveals the section, and notices changes late (narrows SPEC §2.1)

The spec shows a single hidden item for a while when its icon changes. Bareto reveals the whole hidden
section for the item's set duration, because showing one item alone means moving it, which is slow and
depends on D8. A change is detected by comparing each watched item's title and width whenever the item
list is read again, so it is noticed at the next refresh, not instantly. Watching accessibility change
notifications from `MenuBarAgent` would close that gap; it needs the Accessibility grant to develop.

## D16. Crash reports use MetricKit and stay local

No third-party crash SDK (the dependency list is fixed). MetricKit delivers the previous run's crash and
hang diagnostics at the next launch; Bareto writes them to `~/Library/Logs/Bareto/` and uploads nothing.

## D17. Verification-only links

Added 2026-11-18: `capture`, `move`, `divider`, `arrange` and `axpress` exist in debug builds only, because
they capture the screen or move things. Links that posted clicks and key presses were written, used twice on
Bareto's own icon, and removed: the owner declined synthesized input on their screen, and a link that any
web page can open must not be able to click or type.

`bareto://diagnose`, `snapshot`, `appearance` and `style` exist so the app can be checked from a terminal
that may not capture the screen. They change nothing a user could not change in Settings, except
`appearance`, which only forces Bareto's own windows light or dark until it quits.

## D18. Hidden items are remembered, and read once at launch (changes SPEC §3.4 "Item discovery")

On macOS 27 a hidden item is absent from the accessibility tree (D7), so the item list cannot be read while
collapsed. The store keeps what each hidden section held when it was last on view and reports those items
(marked not on screen) until their app quits. A section is only trusted once it has been on view for 0.6 s,
because the bar lists it half empty while it animates.

For the same reason Bareto no longer hides at the instant it launches: it reads the bar first, which leaves
hidden items visible for about a second after launch.

Not persisted: after a relaunch the memory is rebuilt from that first read.

## D19. Accessibility reads are bounded per app

The agent's tree holds elements owned by other apps, and the default six-second timeout applied to each of
their attributes: one unresponsive app (Zoom here) made a read take over a minute. A process-wide 0.3 s
timeout is set, and an app that fails to answer is skipped for 30 s. Reads still run on the main thread.

## D20. Item names

An app with a single item is shown under the app's name: many items label themselves for code ("menubarIcon")
or not at all. Apps with several items keep their labels; live values after a comma are dropped.

## D21. Findings from the owner's first hands-on session (2026-11-18)

A screen recording showed hiding as a second-long slide with a stall, and a marker glyph sweeping across the
bar on reveal. Measured afterwards with a frame recorder (`bareto://record`, debug builds):

- **Growth has a speed limit.** 40 pt every 16 ms works. 40 pt every 4 ms, and a single jump, make the system
  discard Bareto's items instead of overflowing their neighbours (the hidden items nudge left and snap back).
  So hiding cannot be instant on macOS 27; the items visibly slide out.
- **Widening the group members one after another** instead of all at once removes the stall: about 0.45 s of
  continuous slide instead of about 1.1 s.
- **On reveal the marker glyph stays invisible for 350 ms**, until the system has moved the narrowed marker
  into place. The bar does not redraw an item for an alpha change alone, so the image is set again as well.
- **Only the display that owns the menu bar exposes items' own buttons.** On every other display a slot holds
  just the owning application. Names are therefore borrowed from the bar that has them, and Bareto recognizes
  its own boundary items by width: each has a length of its own, one point apart (12, 14 at rest; cap, cap − 1,
  … when wide).
- **A read taken while a divider is changing width cannot recognize it.** Such a read once concluded "nothing
  is hidden" and cancelled a hide half way. An item now leaves a hidden section only on a read taken while
  that section has been on view for 0.6 s with its divider recognizable.
- **Two copies fought over the bar.** With a copy in `/Applications` and one in the build folder, macOS
  launched the first for every `bareto://` link while the second was running; both placed dividers and moved
  items. A second copy now quits at launch.
- **Crash fixed:** a link that launches Bareto arrived before launch had finished and hit an object that did
  not exist yet (crash report `Bareto-2026-11-18-091929.ips`). Links are queued until launch is done.
- **Bareto's own icon can no longer be hidden** by any layout, including a hand-made one.
- Real clicks work: the recording shows the icon toggling the hidden section and the right-click menu showing
  and hiding the always-hidden section. Synthesized clicks never did.

## D22. Findings from the second recording (2026-11-18)

- **Always-hidden items showed during a normal reveal.** The always-hidden group was widened only once the
  hidden section was revealed, which takes about a second; until then its items were in the bar (one stayed
  visible for the whole reveal). The group now stays wide whenever its section is not on view. Verified:
  with two always-hidden and three hidden items, a reveal shows the three and never the two.
- **A relaunch could change what counted as hidden.** macOS puts a relaunched app's status items back only
  roughly, so a marker could come back on the other side of an item. Positions are therefore no longer the
  record: the hidden and always-hidden lists are saved (UserDefaults, `lastKnownSections`) whenever a settled
  read changes them, and put back at launch by moving items. Verified over three relaunches.
- All boundary items now widen in one ordered sequence (always-hidden group first), never two at once.
- Still visible, by necessity: items slide out on hide (D21), and on reveal they can slide in over about a
  quarter of a second when the fillers were still in the bar.

## D23. Instant hiding without `«`: works within a session, not across a relaunch (parked)

The owner asked for no slide, no `«`, and no pointer movement. An attempt lives on the branch
`experiment/instant-hide`. It is not merged, because it could not be made to survive a relaunch.
What was measured on macOS 27.2, for whoever picks it up:

**What works**
- A status item that is switched in (`isVisible = true`) already wide takes effect in one frame, with
  no slide. Only *growing* an item that is in the bar has the speed limit of D21.
- The system shows `«` only when the first item that does not fit would still start on the display.
  If widths are chosen so that it would start left of the display's edge, the section goes without
  `«`. (Varied filler widths 400–750 pt: `«` at 400 and 700, none at 500, 600, 650.)
- An item wider than half of a display is dropped on that display and then hides nothing there
  (1000 pt fillers: no effect at all on the 1512 pt display). So the narrowest display still caps
  the width, and a wide display needs several items.
- A status item cannot take less than 16 pt, even at length 0.
- With fillers switched in right of a narrow marker, three hide/reveal cycles were instant, with no
  `«`, and always-hidden items never showed.

**What does not**
- Where a switched-in item lands. An item whose name the system has a position for goes back
  there; one it has none for goes to the far left, like a new item. Bareto cannot read or set
  those positions (the `NSStatusItem Preferred Position` defaults other apps carry are not
  written for Bareto's items, and writing them had no effect).
- Across a relaunch. Re-created items come back in arrangements that differ from run to run (the
  eight fillers: three different orders after three clean quits), even when parked at rest next
  to their markers before quitting. Markers, always in the bar, come back in place.
- Creation order. A set created in one go and left alone lines up in reverse order of creation,
  every time. But the fillers must then stay in the bar; once switched out and in again they are at
  the far left, left of everything they are meant to push out.
- Dragging Bareto's own fillers into place. It fails often, and every synthesized drag fails while
  the owner is using the pointer. (On `main`, drags now wait for 1.2 s without input and give up
  after 12 s rather than fight the hand.)

**Ways forward not yet tried**
- Fillers that are always in the bar (never switched out): 16 pt each, so a visible gap of
  16 pt × count right of each marker while its section is on view, but no dependence on
  remembered positions within a session. Closing would then have to be done by switching each
  filler out and straight back in, which needs the system to have a position for it.
- A single display no wider than about 1500 pt needs no fillers at all: one marker of up to half
  the display covers the room right of the notch. Instant hiding could ship for that case alone.

## D24. The Shelf: a dropdown instead of revealing in the bar (addition to SPEC §2.3)

After three attempts at a clean in-bar reveal (D21–D23) the owner asked for "a dropdown or something, where
we can create groups", and chose an icon grid. So:

- Clicking the Bareto icon opens the **Shelf**, a panel under the icon with every item that is out of the
  bar, as app icons in rows, grouped under the owner's group names. The bar itself no longer changes on a
  click, so there is no slide and no `«` in everyday use. (The old behaviour is one switch away, in
  Settings → Items and Groups.)
- Items are assigned from a list (Settings → Items and Groups): Menu bar, Hidden, or a group. Bareto moves
  the item itself. Nothing has to be ⌘-dragged by hand, which the owner could not do reliably.
- Clicking an icon in the Shelf opens that item's own menu as a menu of Bareto's, read from the owning app
  while the item stays out of the bar; choosing an entry presses it in that app. An item with no readable
  menu (one that opens a window or popover) falls back to revealing its section and pressing the item.
- Icons are the apps' icons. Pictures cut out of the menu bar bring a square of the bar's colour along and
  looked wrong next to them.

Config schema 7 adds `shelf` (the switch and the groups). The Secondary Bar stays as it was.

Not yet seen working by a person: clicking icons in the Shelf, and choosing an entry from a rebuilt menu.

## D25. By default Bareto no longer hides anything (changes SPEC §2.1)

The owner, after a move from the list failed: "why the moving thingy? It tried but it couldn't, can we just
omit that?" The moving cannot be made dependable: macOS offers no way to take another app's item out of the
bar except dragging it left of a marker, a synthesized drag fails whenever the pointer is in use, and on a
notched display most items sit in the system's own `«`, where they cannot be dragged at all.

So hiding is now an option that starts off (`shelf.hidesItems`, config schema 8):

- **Off (default):** Bareto has no markers or fillers in the bar and never moves anything. The Shelf lists
  every item of every other app, in the owner's groups, and opens each from there. That includes items
  macOS itself has pushed into `«`, because their menus are read from the owning app, not from the bar.
  Assigning a group changes nothing in the bar.
- **On:** the behaviour described so far: grouped and hidden items are dragged out of the bar, the Shelf
  lists what is out of it, profiles and triggers move items.

What this gives up by default: the bar itself is not tidied. Reveal, the Secondary Bar, the notch handling,
layouts in profiles and show/hide trigger actions only do something with the option on.

## D26. Hiding is removed altogether (changes SPEC §2.1, §2.2, §3.4 and M1, M2, M5)

The owner, after the optional hiding of D25 kept failing: "shelf and second bar; hidden one and always
hidden, let's remove it, it's super buggy".

What was measured before removing it: on the 1512 pt notched display only 12 of 19 items fit beside the
notch. The rest sit in macOS's own `«`, are not drawn, and cannot be dragged by Bareto or by hand. A
synthesized ⌘-drag also fails whenever the pointer or keyboard is in use. Other apps of this kind either
leave the dragging to the user (Hidden Bar, Dozer) or synthesize drags as Bareto did and carry the same
class of faults (Ice, Bartender).

Removed: the hidden and always-hidden sections, the divider and filler status items, the synthesized
drags, reveal and auto-rehide, the Menu Bar Layout and Notch panes, saved layouts in profiles, show/hide
trigger actions, "show briefly when an item changes", the item show/hide/toggle and reveal commands
(links, AppleScript, Shortcuts), and the synthesized click the item activator fell back to. D7, D8, D18
and D21–D25 describe that machinery and are history now.

What is left, and how it changed:

- **Shelf and Secondary Bar** both list every other app's item in the Shelf's groups. Both open an item
  the same way: its menu is read from the owning app and rebuilt, or the item is pressed in its app.
- **Bareto posts no pointer or keyboard events at all**, except the paste the Command Bar's clipboard
  history performs on request.
- **Profiles** hold styles and spacing only. A trigger's only action is switching profile. The style in
  use now follows the profile a trigger or a display pairing calls for, not just the selected one;
  before, such a switch only changed the layout.
- **The Bareto icon** opens the Shelf, or the Secondary Bar, or its menu when neither is set.
- **Config schema 9** drops `general`, `notch`, `itemOptions`, `shelf.hidesItems`, each profile's
  `layout` and the show/hide trigger actions. `general.hoverDelay` moves to `secondaryBar.hoverDelay`.
- New: a hotkey, a link (`bareto://shelf`), an AppleScript command and a Shortcuts action for the Shelf;
  per-item hotkeys are set in Items and Groups.

## D27. Hiding comes back as a cover (addition to SPEC §2.1)

The owner missed the hidden and always-hidden sections and asked for them "not buggy at all". Real
hiding cannot be that on macOS 27 (D7, D23, D26), so nothing is hidden for real:

- Each item is set to Shown, Hidden or Always hidden in Settings. Bareto still posts no pointer or
  keyboard events and changes no item's length.
- Bareto also adds a `‹` marker status item, the button that shows and hides. Where it or any item
  sits hides nothing. The first version hid everything the user ⌘-dragged left of the marker, and an
  optional `|` marker further left made what stood left of it always hidden. The owner cannot
  ⌘-drag menu bar items by hand on their Mac (cause not found, Bareto not involved as far as could
  be told), so on 2026-11-24, after turning it on and finding nine items gone, they asked for hiding
  by position to be removed. The `|` marker and `curtain.alwaysHidden` went with it; the key is
  ignored if an older config still has it.
- Per display, windows one level above the status items cover each run of neighbouring hidden items
  (`CurtainLayout`). They take the clicks meant for what is underneath. Items that show keep their
  places, so a hidden item between two shown ones leaves a gap.
- The cover shows a picture of the bar's background: the display captured with every window at the
  menu bar's level or above left out (`SystemBarBackdropCapture`). Measured on 27.2: the bar is one
  window per display, titled "Menubar", at level 24, and the picture matches the real bar pixel
  for pixel on both displays. Without Screen Recording the cover is a blur.
- Holding ⌘ with the pointer in the menu bar makes the covers let clicks through and fade to a quarter, so a covered item can be
  ⌘-dragged (2026-12-21: the owner now can ⌘-drag items). The bar is read again when ⌘ is let go and
  whenever the picks change in Settings, so a cover never stays where an item used to be. The capture never
  includes the bar's own window (2026-11-24: not even its icons), so the dark line along the bar's
  bottom edge cannot be copied; covers stop 1 pt short of the bottom so that line stays whole.
- An optional `|` marker further left makes an always-hidden section: it stays covered when the
  hidden items show. Option-click or right-click on `‹` lifts everything.
- States: closed, hidden shown, all shown. Shown items are covered again after a delay, but not while
  the pointer is in the bar.
- The marker's own window posts a move notification whenever something right of it changes width
  (measured). The bar is read again 120 ms later, and covers left of the marker shift at once.
  Neither happens while a mouse button is down, so a drag by hand is never read over.

Costs and limits: no room is freed; the cover is absent in full-screen spaces; a covered item that
changes width by itself is not noticed until the next read; a new marker starts at the far left (on
the notched display that is inside the system's `«`, so it has to be dragged on a display where it
shows). The picture is taken again on a space change, wake, appearance change, style change and every
five minutes while a cover is up; that timer is a second standing exception to "no polling" (D6).

Config schema **10** adds `curtain` (off by default); schema **11** adds the per-item picks. New link `bareto://hidden` and a hotkey. No
AppleScript or Shortcuts command yet.

## D5. Diagnostics hook for terminal verification

Screen capture from the terminal is not permitted on this Mac, so behavior is verified through a
machine-readable snapshot: `open bareto://diagnose` makes the running app write
`~/Library/Application Support/Bareto/diagnostics.json`; `Bareto --diagnose` prints the same for a
fresh process. This is an addition to the spec, not a replacement for visual checks.

## D6. Permission polling only while a permission screen is visible

Screen Recording has no change notification. The onboarding and General panes poll once a second while
visible and stop when closed. Accessibility changes also arrive through the
`com.apple.accessibility.api` distributed notification. Nothing polls while the app idles, which keeps
the "no polling loops" rule. The clipboard poll was the one standing exception until the Command Bar
went (D29).

## D28. No pills style

Removed at the owner's request on 2026-11-24. It was the only style that needed the items' frames,
so the overlay no longer follows the bar's items. Config schema **12** turns a saved `pills` style
into `glass`.

## D29. No Command Bar, no Secondary Bar switch (changes SPEC §2.3, M4)

Removed at the owner's request on 2026-12-21. The Command Bar went with its clipboard history (the
only polling loop), its synthesized ⌘V paste, the `bareto://command-bar` link and its hotkey; the
menu-contents reader it shared with the Shelf moved to `MenuBar/`. Config schema **14** drops the
`commandBar` section. The Secondary Bar lost its on/off switch: it opens only from what is set to
open it, and what a click on the Bareto icon opens (Shelf, Secondary Bar or the menu) is one picker
in General. Schema **13** drops `secondaryBar.enabled`, clearing the bar's hover and icon openers
where it was off so it stays closed.

## D30. Settings audit (2026-12-21)

At the owner's request: Spacing is one system-wide value in Appearance, no longer part of a profile
(apps read it only when they start, so it could never follow a profile switch; schema **15** drops
`profiles[].spacing`). The Spacing and Secondary Bar panes are gone: the bar's position joined its
style in Appearance, its hotkey and keys joined the Shelf's in Items and Groups. Both "pointer rests"
behaviours sit side by side in General. Appearance's groups are called group icons, apart from the
Shelf's groups. The Accessibility rationale no longer says Bareto moves items.
