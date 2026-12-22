# ADR 4: macOS 27 has no per-item status windows (changes SPEC §3.4 "Item discovery")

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
