# ADR 10: Pointer monitors are installed on demand

Hover and scroll reveal need global pointer monitors. Movement is monitored only while a hover option
is on or something is revealed; with the defaults an idle Bareto receives no pointer events at all.
