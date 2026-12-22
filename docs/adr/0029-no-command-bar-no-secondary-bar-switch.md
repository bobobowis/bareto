# ADR 29: No Command Bar, no Secondary Bar switch (changes SPEC §2.3, M4)

Removed at the owner's request on 2026-12-21. The Command Bar went with its clipboard history (the
only polling loop), its synthesized ⌘V paste, the `bareto://command-bar` link and its hotkey; the
menu-contents reader it shared with the Shelf moved to `MenuBar/`. Config schema **14** drops the
`commandBar` section. The Secondary Bar lost its on/off switch: it opens only from what is set to
open it, and what a click on the Bareto icon opens (Shelf, Secondary Bar or the menu) is one picker
in General. Schema **13** drops `secondaryBar.enabled`, clearing the bar's hover and icon openers
where it was off so it stays closed.
