# ADR 17: Verification-only links

Added 2026-11-18: `capture`, `move`, `divider`, `arrange` and `axpress` exist in debug builds only, because
they capture the screen or move things. Links that posted clicks and key presses were written, used twice on
Bareto's own icon, and removed: the owner declined synthesized input on their screen, and a link that any
web page can open must not be able to click or type.

`bareto://diagnose`, `snapshot`, `appearance` and `style` exist so the app can be checked from a terminal
that may not capture the screen. They change nothing a user could not change in Settings, except
`appearance`, which only forces Bareto's own windows light or dark until it quits.
