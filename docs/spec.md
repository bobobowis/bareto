# Bareto — Menu Bar Manager for macOS (Bartender 7–class replica spec)

> Source analyzed: https://www.macbartender.com/bartender7/ (fetched 2026-11-17), plus the Bartender 5 feature page for long-standing features the v7 page only mentions in passing.
> Goal: build an **original** app with the same feature set. Do not reuse Bartender's name, icon, artwork or copy.

---

## 1. Product summary

macOS menu bar manager. User decides which status items (menu bar extras) are **shown**, **hidden** (revealed on demand) or **always hidden** (only in a secondary bar or search). Adds automation (triggers, profiles), keyboard-first access (Command Bar), visual styling of the menu bar, notch handling, and no-code custom menu bar items (widgets).

**Pillars**
1. **Hide & reveal**: declutter, show items only when needed.
2. **Keyboard-first**: every action is reachable without the mouse.
3. **Context-aware**: triggers and profiles change the bar automatically.
4. **Look**: restyle the system menu bar.
5. **Extend**: user-made menu items with live data and scripts.

---

## 2. Feature inventory

### 2.1 Core: hiding & sections
| Feature | Behavior |
|---|---|
| Three sections | `Shown` (always visible), `Hidden` (visible after reveal), `Always Hidden` (never in menu bar; Secondary Bar / search only). |
| Quick Reveal | Reveal hidden items by **click** on app icon, **hover** over menu bar empty area, **scroll/swipe** on menu bar, or **hotkey**. Auto-rehide after a timeout, or when focus leaves. |
| Show for updates | Temporarily show a hidden item when its icon changes (e.g. a sync badge). Per-item toggle and duration. |
| New item placement | Setting: newly seen items land in Shown or Hidden. |
| Reorder | Drag items between sections in Settings (live preview mirrors the menu bar). |

### 2.2 Secondary Bar (the "Bartender Bar" equivalent)
- Floating panel under the menu bar that hosts Hidden / Always Hidden items.
- Summon with hover, click or hotkey.
- Customizable placement (under the app icon, left, centered, right; per display).
- Themed independently from the menu bar. Default look: translucent glass material (macOS 26+ Liquid Glass via `NSGlassEffectView` when available, `NSVisualEffectView` fallback).
- Clicking an item in the bar forwards the click to the real status item, so its native menu opens.

### 2.3 Command Bar (new in v7)
- Spotlight-style palette (global hotkey).
- Fuzzy search across all menu bar items (by app name, item title, accessibility description).
- Actions on result: open its menu (click), show it temporarily, move it to a section.
- Type-ahead into the item's **menu contents**: search the menu items inside an extra and trigger them (AX menu traversal).
- **Clipboard history** integrated: recent copies, searchable, paste on Enter.
- Fully keyboard-driven: arrows, Enter, Esc, ⌘1–9 quick picks.

### 2.4 Zero-mouse operation
- Every menu bar item can get a hotkey: "show + activate".
- Keyboard navigation in the Secondary Bar (←/→, Enter opens menu).
- Command Bar covers the rest. Settings fully keyboard-accessible.

### 2.5 Triggers (automation)
Condition → action. Actions: show item(s), hide item(s), switch profile.

Built-in conditions:
| Condition | Example from source |
|---|---|
| Battery: on battery / below % / charging | Show battery item when unplugged |
| Wi-Fi: SSID join/leave, unknown/public network | Show VPN item on public Wi-Fi |
| App running / frontmost | Show mic item during meetings (Zoom, Meet in browser) |
| Mic / camera in use | Show mic item during meetings |
| Focus mode | Switch to "Focus" profile |
| Time/date schedule | Work hours profile |
| Location (coarse) | Home vs. office |
| Display configuration | External monitor attached → "Working" profile |
| Script result | Run shell/AppleScript, act on exit code / stdout |

Combine conditions with AND/OR. Triggers fire on enter and revert on exit (reversible) unless marked one-shot.

### 2.6 Profiles (formerly Presets)
- Named, complete menu bar layouts (section of every item, order, style, spacing). Examples: Working, Focus, Gaming, On the Go.
- Instant switch: hotkey, trigger, Command Bar, Shortcuts, AppleScript.
- Can be paired with a display setup (auto-apply on that arrangement).

### 2.7 Notch management
- Detect notch via `NSScreen.safeAreaInsets` / `auxiliaryTopLeftArea` / `auxiliaryTopRightArea`.
- Detect items hidden behind the notch or truncated by a crowded app menu (item frame overlaps the notch rect or is off-screen).
- Options: auto-hide the blocked items; move them to the Secondary Bar; one-click restore; swap Shown/Hidden on demand (hotkey shows hidden set and hides shown set).

### 2.8 Styling the menu bar
Draw an overlay window behind the menu bar at `NSStatusWindowLevel - 1` (or a click-through borderless window under the system bar, as Ice does).
- Styles: **Glass**, **Pills** (capsule behind each item / group), **Outline**, **Gradient**, **Solid**.
- Tint color, opacity, border, shadow, rounded bar corners / inset "floating" bar.
- Separate light / dark appearance values.
- Secondary Bar has its own style set.

### 2.9 Spacing
Change the system's status item padding:
- Default, Small (~ +2 items), Tiny (~ +4 items).
- Implementation: write `NSStatusItemSpacing` and `NSStatusItemSelectionPadding` in the `-currentHost` global domain (`defaults -currentHost write -globalDomain NSStatusItemSpacing -int 6`), then relaunch affected apps (or prompt the user to log out). Restore defaults on uninstall.

### 2.10 Organization elements
- **Spacers**: our own `NSStatusItem`s, sized width, optional **label**, **emoji** or **SF Symbol**.
- **Groups** (from v5): combine several items under one icon; click to expand inline or as a popover.

### 2.11 Custom menu items (widgets)
No-code builder for user-created status items.
- **Data sources (built-in)**: CPU, GPU, RAM, network, disk, battery, now playing (music), focus status, next calendar event, clock/world clock, weather (optional).
- **Custom script source**: shell / AppleScript / JS (JXA), interval or on-demand, stdout → title (support simple formatting: SF Symbol tokens, color).
- **Display**: icon + text template (`{cpu.percent}%`), sparkline, progress ring.
- **Click action**: open app/URL, run script, show menu built from script output (SwiftBar/xbar style lines), run Shortcut.

### 2.12 Screen Recording independence (new in v7)
- Works **without** Screen Recording permission: items are shown in Settings / Secondary Bar / Command Bar using the **owning app's icon** (`NSRunningApplication.icon`) instead of the item's live image.
- With permission: live item images via `ScreenCaptureKit` (`SCScreenshotManager.captureImage` on the item window).

### 2.13 Integrations
- **Shortcuts app**: App Intents — ShowItem, HideItem, ToggleItem, ActivateItem, SwitchProfile, RevealHidden, GetProfiles.
- **AppleScript**: `.sdef` with the same verbs (`tell application "Bareto" to activate profile "Focus"`).
- **Siri**: free via App Intents + `AppShortcutsProvider` phrases.
- **Agents**: page mentions agent compatibility. Expose the same verbs via URL scheme (`bareto://profile/Focus`) and a small local CLI/MCP-friendly interface.

### 2.14 Performance / quality bar
"Smoother, faster, more responsive": reveal animation < 100 ms to first frame, no menu bar flicker on hide/show, idle CPU ≈ 0 %, no polling loops (event driven via AX notifications + NSWorkspace notifications).

---

## 3. Technical architecture

### 3.1 Stack
- Swift 6, SwiftUI for Settings / Command Bar / widget builder, AppKit for status items, panels, overlay windows.
- Min target: macOS 14. Liquid Glass styling gated to macOS 26+ (`if #available`).
- Distribution: Developer ID + notarization, Sparkle 2 updates. Not sandboxable (needs Accessibility + event synthesis) → no Mac App Store build.
- Reference open-source projects to study (MIT/GPL — check licenses before copying code): **Ice** (jordanbaird/Ice), **Hidden Bar**, **Dozer**, **SwiftBar** (widget scripts), **Maccy** (clipboard history).

### 3.2 Permissions
| Permission | Why | Required? |
|---|---|---|
| Accessibility | Enumerate menu bar extras (`AXUIElement`), press items, read their menus, move items | **Yes** |
| Screen Recording | Live images of items | Optional (fallback to app icons) |
| Input Monitoring | Global hotkeys via event tap (or use `RegisterEventHotKey` / KeyboardShortcuts pkg, which doesn't need it) | Avoid |
| Location | Location trigger | Optional, on demand |
| Calendar | Calendar widget | Optional, on demand |
| Automation (Apple Events) | Now Playing / scripts | On demand |

Onboarding: permissions screen with live status and deep links (`x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`).

### 3.3 Modules
```
Bareto/
  App/                 AppDelegate, lifecycle, login item (SMAppService)
  MenuBar/
    ItemDiscovery      enumerate extras (CGWindowList + AX), stable item identity
    ItemMover          reorder items via synthesized ⌘-drag events
    SectionController  control items (dividers) that implement hide/reveal
    RevealController   click/hover/scroll/hotkey reveal, auto-rehide
    NotchDetector
    Spacing            NSStatusItemSpacing defaults
  SecondaryBar/        NSPanel + item mirror views, click forwarding
  CommandBar/          palette panel, fuzzy search, menu traversal, clipboard history
  Automation/
    TriggerEngine      conditions → actions, evaluation
    Conditions/        Battery, WiFi, App, MicCamera, Focus, Schedule, Location, Display, Script
  Profiles/            Profile model, apply/diff
  Styling/             overlay window renderer, style models
  Widgets/             data sources, script runner, custom NSStatusItems, builder UI
  Integrations/        AppIntents, AppleScript sdef, URL scheme
  Persistence/         Codable JSON in Application Support, import/export, iCloud optional
  Settings/            SwiftUI settings window
```

### 3.4 Key mechanisms

**Item discovery**
- `CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)` → filter `kCGWindowLayer == kCGStatusWindowLevel (25)`; gives window ID, owner PID, frame.
- AX: for each running app, `AXUIElementCreateApplication(pid)` → `kAXExtrasMenuBarAttribute` → children = status items (title, description, frame, `AXPress`).
- Identity key: `bundleID + AX identifier/title + index` (titles can change; persist mapping, tolerate drift). macOS 26 renamed Control Center items to separate windows — handle Control Center/SystemUIServer items specially.
- Observe: `NSWorkspace.didLaunch/didTerminateApplication`, AX `kAXCreatedNotification`/`kAXUIElementDestroyedNotification`/`kAXMovedNotification`.

**Hide/reveal (divider technique)**
- Own two `NSStatusItem`s: `HiddenDivider` and `AlwaysHiddenDivider`, placed via `autosaveName` + preferred position.
- Hide: set divider `length` to a huge value (e.g. 10 000 pt) → items left of it are pushed off-screen. Reveal: set length to ~0. Same for always-hidden divider.
- Users never see dividers in normal state (zero-width, or a chevron when revealed).

**Reordering / moving items between sections**
- macOS only lets the user ⌘-drag status items. Synthesize it: `CGEvent` mouse down with `.maskCommand` at item center → drag events → mouse up at target X (post to `.cghidEventTap`). Hide cursor during move, restore position after. Verify via re-scan; retry with back-off.

**Click forwarding (Secondary Bar / Command Bar)**
- Briefly reveal the hidden section, then `AXUIElementPerformAction(item, kAXPressAction)`; fallback: synthesized left-click at item frame. Keep revealed while the item's menu is open (watch for menu window at `kCGPopUpMenuWindowLevel`), rehide after it closes.

**Menu search (Command Bar)**
- After `AXPress`, read the opened menu via `kAXChildrenAttribute` of the `AXMenu`, walk `AXMenuItem` titles; index lazily, cache per item, invalidate on open.

**Styling overlay**
- Borderless, click-through (`ignoresMouseEvents = true`) `NSWindow` per screen covering the menu bar frame, level just below status items, `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]`. Draw style in a CALayer tree. Pills need item frames → re-layout on item move notifications. Handle fullscreen spaces (hide), menu bar auto-hide setting, and wallpaper-tinted bar.

**Hotkeys**: `KeyboardShortcuts` (sindresorhus) package, Carbon `RegisterEventHotKey` under the hood, no Input Monitoring prompt.

**Hover / scroll reveal**: `NSEvent.addGlobalMonitorForEvents(.mouseMoved, .scrollWheel)` filtered to the menu bar rect (needs Accessibility only). Debounce hover (~250 ms, configurable).

**Trigger engine**
- Each condition is a publisher (`AsyncStream<Bool>`): Battery (`IOPSNotificationCreateRunLoopSource`), Wi-Fi (`CWWiFiClient` event delegate; SSID requires Location permission), App (NSWorkspace notifications), Mic/Camera (CoreAudio `kAudioDevicePropertyDeviceIsRunningSomewhere`, CoreMediaIO), Focus (`INFocusStatusCenter` — only "focused or not"; per-mode via Shortcuts automation calling our intent), Schedule (timers), Location (CLMonitor regions), Display (`CGDisplayRegisterReconfigurationCallback`), Script (interval runner).
- Engine combines with AND/OR, debounces, computes desired state = base profile + active trigger overrides in priority order, applies diff.

**Profiles apply**: compute target ordering → minimal set of moves via ItemMover → apply style/spacing → persist active profile.

**Clipboard history**: poll `NSPasteboard.general.changeCount` every 0.5 s (no notification API), store text/images/files, ignore `org.nspasteboard.ConcealedType` / `TransientType`, cap size, local only, encrypted at rest optional.

### 3.5 Data model (sketch)
```swift
struct MenuItemID: Hashable, Codable { let bundleID: String; let key: String }

enum Section: String, Codable { case shown, hidden, alwaysHidden }

struct ItemPlacement: Codable { let id: MenuItemID; var section: Section; var order: Int
                                var showOnUpdate: Bool; var hotkey: Hotkey? }

struct Profile: Codable, Identifiable {
  let id: UUID; var name: String
  var placements: [ItemPlacement]
  var menuBarStyle: BarStyle; var secondaryBarStyle: BarStyle
  var spacing: Spacing            // .default, .small, .tiny
  var displaySetup: DisplaySignature?
  var hotkey: Hotkey?
}

struct Trigger: Codable, Identifiable {
  let id: UUID; var name: String; var enabled: Bool
  var match: Match                // .all, .any
  var conditions: [Condition]
  var actions: [TriggerAction]    // .show([MenuItemID]), .hide([..]), .profile(UUID)
  var revertOnExit: Bool
}

struct BarStyle: Codable {
  var kind: Kind                  // glass, pills, outline, gradient, solid, none
  var tint: RGBA; var gradient: [RGBA]?; var border: Border?; var shadow: Bool
  var cornerRadius: Double; var inset: Bool
}

struct Widget: Codable, Identifiable {
  let id: UUID; var source: DataSource   // .builtin(.cpu) | .script(ScriptSpec)
  var template: String; var symbol: String?; var refresh: TimeInterval
  var clickAction: WidgetAction
}
```
Storage: `~/Library/Application Support/Bareto/config.json` (versioned schema, migrations), export/import `.bareto` file.

---

## 4. UX surfaces

1. **App icon status item**: click = reveal hidden; right-click = menu (Settings, Profiles ▸, Command Bar, Quit).
2. **Settings window** (sidebar):
   - General (launch at login, reveal methods, auto-rehide delay, new item placement)
   - Menu Bar Layout (three lanes with drag-drop, live images or app icons, per-item options: show on update, hotkey)
   - Secondary Bar (enable, placement, trigger, style)
   - Command Bar (hotkey, clipboard history on/off, retention)
   - Appearance (menu bar style editor with live preview, light/dark)
   - Spacing
   - Profiles (list, duplicate, hotkey, display pairing)
   - Triggers (rule builder)
   - Widgets (builder: source → template → click action → preview)
   - Notch
   - Integrations (Shortcuts, AppleScript, URL scheme docs)
   - License / About
3. **Onboarding**: welcome → permissions → pick items to hide (pre-suggest: system clock and Control Center shown, rest hidden) → hotkey setup.
4. **Command Bar panel**: centered `NSPanel` (`.nonactivatingPanel`), search field, result list with sections: Menu Bar Items, Menu Contents, Profiles, Clipboard.

---

## 5. Business model (as observed)
| Tier | Model | Includes |
|---|---|---|
| Standard | One-time | Current major version + previous version for older macOS; hiding, secondary bar, triggers, widgets |
| Pro | Yearly subscription, 14-day trial | All standard + pro suite ("Top Shelf" add-on), future majors while subscribed |
| Lifetime supporter | One-time, higher price | Everything forever |
| Other | 4-week free trial, multi-Mac license, upgrade discount, Setapp listing | |

Replica: implement licensing as a pluggable module (e.g. Paddle / LemonSqueezy / own server, offline-validated signed license file). Can skip for MVP.

---

## 6. Build roadmap

| Phase | Scope | Exit criteria |
|---|---|---|
| **M0 Skeleton** | App, status icon, login item, permissions onboarding, Settings shell | Runs, shows permission state |
| **M1 Hide/Reveal** | Discovery, dividers, Shown/Hidden/Always-Hidden, click/hotkey reveal, auto-rehide, persistence | Hide 10 third-party items, survive relaunch |
| **M2 Layout editor** | Drag lanes in Settings, ItemMover (⌘-drag synthesis), app-icon fallback, ScreenCaptureKit images | Reorder reliably across 20+ items |
| **M3 Secondary Bar** | Panel, click forwarding, hover/scroll reveal, notch detection + auto-move | Notched MacBook: no item lost behind notch |
| **M4 Keyboard** | Per-item hotkeys, Command Bar search, menu-contents search, clipboard history | Do every M1–M3 action without mouse |
| **M5 Automation** | Profiles, trigger engine with all conditions, display pairing | Wi-Fi/battery/meeting demos work |
| **M6 Look** | Overlay styles, spacing, spacers/labels/emoji/SF Symbols, groups | All five styles in light & dark, fullscreen-safe |
| **M7 Widgets** | Built-in data sources, script widgets, builder UI | CPU + Now Playing + script widget live |
| **M8 Integrations** | App Intents/Siri, AppleScript sdef, URL scheme | Shortcut switches profile |
| **M9 Ship** | Sparkle, notarization, licensing, crash reporting, perf pass | Idle CPU ≈ 0 %, notarized DMG |

---

## 7. Risks & gotchas
- **Private behavior dependency**: hiding relies on status bar layout, not public API; each macOS beta can break it. Keep a per-OS compatibility layer and test matrix.
- **⌘-drag synthesis** is fragile (timing, multiple displays, menu bar on every display in macOS 14+). Verify after each move, retry.
- **Item identity** drifts (apps changing titles, multiple items per app, Control Center items). Need heuristic matching + user "re-link" UI.
- **Wi-Fi SSID** needs Location permission since macOS 14.
- **Focus mode per-mode detection** is not public; rely on Shortcuts automations calling our intents.
- **Spacing change** only applies after apps relaunch; communicate clearly.
- **Fullscreen / auto-hide menu bar / multiple displays**: overlay windows and Secondary Bar must follow the active menu bar screen.
- **Privacy**: clipboard history and screen captures stay local; honor concealed pasteboard types.

---

## 8. Out of scope / unknown from source
- "Top Shelf" Pro feature: named only, no description on the page.
- Exact "agent compatibility" mechanism not described; spec proposes URL scheme + intents.
- No technical internals published; Section 3 is our design, informed by open-source menu bar managers.
