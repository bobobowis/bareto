# ADR 13: Widgets sample on timers

A widget is a live readout, so it re-reads its source every N seconds (minimum 1 s, per widget). This is
the feature, not background polling: with no widgets configured no timer exists. Six widgets, two at 1 s,
cost 1.6% CPU here. Now Playing is event-driven (notifications from Music and Spotify).
