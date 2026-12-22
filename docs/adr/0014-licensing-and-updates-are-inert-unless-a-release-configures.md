# ADR 14: Licensing and updates are inert unless a release configures them

The spec lists licensing as skippable for an MVP and names no vendor. Bareto has an offline verifier
(Ed25519 signature over a small JSON payload, 28-day trial) and Sparkle wired in, but both stay off unless
`make release` is given keys: no public license key means nothing is enforced, and no feed address plus
signing key means the app never contacts a server. Even when enforced, an ended trial only shows in About;
no feature is switched off, because the business rules are the owner's call.

The made-up feed address that an early Info.plist carried was removed: a shipped app must not poll a
domain nobody controls.
