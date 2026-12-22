# ADR 25: By default Bareto no longer hides anything (changes SPEC §2.1)

The owner, after a move from the list failed: "why the moving thingy? It tried but it couldn't, can we just
omit that?" The moving cannot be made dependable: macOS offers no way to take another app's item out of the
bar except dragging it left of a marker, a synthesized drag fails whenever the pointer is in use, and on a
notched display most items sit in the system's own `«`, where they cannot be dragged at all.

So hiding is now an option that starts off (`shelf.hidesItems`, config schema 8):

- **Off (default):** Bareto has no markers or fillers in the bar and never moves anything. The Shelf lists
  every item of every other app, in the owner's groups, and opens each from there. That includes items
  macOS itself has pushed into `«`, because their menus are read from the owning app, not from the bar.
  Assigning a group changes nothing in the bar.
- **On:** the behaviour described so far: grouped and hidden items are dragged out of the bar, the Shelf
  lists what is out of it, profiles and triggers move items.

What this gives up by default: the bar itself is not tidied. Reveal, the Secondary Bar, the notch handling,
layouts in profiles and show/hide trigger actions only do something with the option on.
