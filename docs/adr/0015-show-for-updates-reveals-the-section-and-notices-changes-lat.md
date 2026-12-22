# ADR 15: "Show for updates" reveals the section, and notices changes late (narrows SPEC §2.1)

The spec shows a single hidden item for a while when its icon changes. Bareto reveals the whole hidden
section for the item's set duration, because showing one item alone means moving it, which is slow and
depends on D8. A change is detected by comparing each watched item's title and width whenever the item
list is read again, so it is noticed at the next refresh, not instantly. Watching accessibility change
notifications from `MenuBarAgent` would close that gap; it needs the Accessibility grant to develop.
