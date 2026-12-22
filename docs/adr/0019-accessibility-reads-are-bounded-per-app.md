# ADR 19: Accessibility reads are bounded per app

The agent's tree holds elements owned by other apps, and the default six-second timeout applied to each of
their attributes: one unresponsive app (Zoom here) made a read take over a minute. A process-wide 0.3 s
timeout is set, and an app that fails to answer is skipped for 30 s. Reads still run on the main thread.
