# ADR 8: Moving items on macOS 27: the spec's ⌘-drag works (SPEC §3.4 "Reordering")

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
