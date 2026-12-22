# ADR 3: Self-signed "Bareto Dev" identity in its own keychain

No Apple Development certificate exists on this Mac. `scripts/setup-signing.sh` creates a self-signed
code-signing certificate in `~/Library/Keychains/bareto-dev.keychain-db` (a dedicated keychain with a
throwaway password, so no keychain prompt ever appears and the login keychain is untouched). The
designated requirement is `identifier "dev.bareto.Bareto" and certificate leaf = H"…"`, which is
stable across rebuilds, so permission grants persist. `scripts/signing-identity.sh` prefers a real
Apple Development identity when one appears.

A self-signed certificate has no Team ID, so the hardened runtime's library validation refuses to
load the bundled Sparkle framework. Self-signed builds therefore use `Resources/Bareto.dev.entitlements`,
which adds `com.apple.security.cs.disable-library-validation`. Builds signed with a real team
identity use `Resources/Bareto.entitlements` and keep library validation on.
