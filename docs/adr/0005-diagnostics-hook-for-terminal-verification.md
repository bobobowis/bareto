# ADR 5: Diagnostics hook for terminal verification

Screen capture from the terminal is not permitted on this Mac, so behavior is verified through a
machine-readable snapshot: `open bareto://diagnose` makes the running app write
`~/Library/Application Support/Bareto/diagnostics.json`; `Bareto --diagnose` prints the same for a
fresh process. This is an addition to the spec, not a replacement for visual checks.
