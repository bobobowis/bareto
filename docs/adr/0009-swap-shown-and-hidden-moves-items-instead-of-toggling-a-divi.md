# ADR 9: "Swap shown and hidden" moves items instead of toggling a divider (SPEC §2.7)

A divider can only hide what is on its left, and the hidden section is left of the shown one, so no
divider state shows the hidden set while hiding the shown set. The swap therefore applies a layout with
the two sections exchanged (Bareto's own icon stays shown) and remembers the original to undo it. It is
as slow as moving the items and depends on D8.
