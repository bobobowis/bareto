# ADR 26: Hiding is removed altogether (changes SPEC §2.1, §2.2, §3.4 and M1, M2, M5)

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
