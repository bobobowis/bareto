# ADR 24: The Shelf: a dropdown instead of revealing in the bar (addition to SPEC §2.3)

After three attempts at a clean in-bar reveal (D21–D23) the owner asked for "a dropdown or something, where
we can create groups", and chose an icon grid. So:

- Clicking the Bareto icon opens the **Shelf**, a panel under the icon with every item that is out of the
  bar, as app icons in rows, grouped under the owner's group names. The bar itself no longer changes on a
  click, so there is no slide and no `«` in everyday use. (The old behaviour is one switch away, in
  Settings → Items and Groups.)
- Items are assigned from a list (Settings → Items and Groups): Menu bar, Hidden, or a group. Bareto moves
  the item itself. Nothing has to be ⌘-dragged by hand, which the owner could not do reliably.
- Clicking an icon in the Shelf opens that item's own menu as a menu of Bareto's, read from the owning app
  while the item stays out of the bar; choosing an entry presses it in that app. An item with no readable
  menu (one that opens a window or popover) falls back to revealing its section and pressing the item.
- Icons are the apps' icons. Pictures cut out of the menu bar bring a square of the bar's colour along and
  looked wrong next to them.

Config schema 7 adds `shelf` (the switch and the groups). The Secondary Bar stays as it was.

Not yet seen working by a person: clicking icons in the Shelf, and choosing an entry from a rebuilt menu.
