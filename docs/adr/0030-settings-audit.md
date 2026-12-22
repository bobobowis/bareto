# ADR 30: Settings audit (2026-12-21)

At the owner's request: Spacing is one system-wide value in Appearance, no longer part of a profile
(apps read it only when they start, so it could never follow a profile switch; schema **15** drops
`profiles[].spacing`). The Spacing and Secondary Bar panes are gone: the bar's position joined its
style in Appearance, its hotkey and keys joined the Shelf's in Items and Groups. Both "pointer rests"
behaviours sit side by side in General. Appearance's groups are called group icons, apart from the
Shelf's groups. The Accessibility rationale no longer says Bareto moves items.
