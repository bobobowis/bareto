# ADR 23: Instant hiding without `«`: works within a session, not across a relaunch (parked)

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
