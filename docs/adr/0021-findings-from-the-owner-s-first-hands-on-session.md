# ADR 21: Findings from the owner's first hands-on session (2026-11-18)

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
