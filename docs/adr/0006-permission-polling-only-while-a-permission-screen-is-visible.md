# ADR 6: Permission polling only while a permission screen is visible

Screen Recording has no change notification. The onboarding and General panes poll once a second while
visible and stop when closed. Accessibility changes also arrive through the
`com.apple.accessibility.api` distributed notification. Nothing polls while the app idles, which keeps
the "no polling loops" rule. The clipboard poll was the one standing exception until the Command Bar
went (D29).
