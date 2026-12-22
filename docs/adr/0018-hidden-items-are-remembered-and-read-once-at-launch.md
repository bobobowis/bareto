# ADR 18: Hidden items are remembered, and read once at launch (changes SPEC §3.4 "Item discovery")

On macOS 27 a hidden item is absent from the accessibility tree (D7), so the item list cannot be read while
collapsed. The store keeps what each hidden section held when it was last on view and reports those items
(marked not on screen) until their app quits. A section is only trusted once it has been on view for 0.6 s,
because the bar lists it half empty while it animates.

For the same reason Bareto no longer hides at the instant it launches: it reads the bar first, which leaves
hidden items visible for about a second after launch.

Not persisted: after a relaunch the memory is rebuilt from that first read.
