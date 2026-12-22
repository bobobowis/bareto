# ADR 12: Hotkeys are stored by KeyboardShortcuts, not in config.json (narrows SPEC §3.5)

The spec's data model carries `hotkey` fields on items and profiles. KeyboardShortcuts already
persists each recorded shortcut in UserDefaults, so the config does not duplicate them. Cost: an
exported config file does not carry hotkeys.
