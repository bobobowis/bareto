# ADR 7: Hiding on macOS 27 works by overflow, not by pushing off-screen (changes SPEC §3.4 "Hide/reveal")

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
