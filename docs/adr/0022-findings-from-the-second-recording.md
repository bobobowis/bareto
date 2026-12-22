# ADR 22: Findings from the second recording (2026-11-18)

- **Always-hidden items showed during a normal reveal.** The always-hidden group was widened only once the
  hidden section was revealed, which takes about a second; until then its items were in the bar (one stayed
  visible for the whole reveal). The group now stays wide whenever its section is not on view. Verified:
  with two always-hidden and three hidden items, a reveal shows the three and never the two.
- **A relaunch could change what counted as hidden.** macOS puts a relaunched app's status items back only
  roughly, so a marker could come back on the other side of an item. Positions are therefore no longer the
  record: the hidden and always-hidden lists are saved (UserDefaults, `lastKnownSections`) whenever a settled
  read changes them, and put back at launch by moving items. Verified over three relaunches.
- All boundary items now widen in one ordered sequence (always-hidden group first), never two at once.
- Still visible, by necessity: items slide out on hide (D21), and on reveal they can slide in over about a
  quarter of a second when the fillers were still in the bar.
