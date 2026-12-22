# ADR 27: Hiding comes back as a cover (addition to SPEC §2.1)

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
