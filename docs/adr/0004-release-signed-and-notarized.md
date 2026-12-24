# 0004 — Release a signed and notarized app on GitHub

- Status: Accepted; the "no automatic updates" part is superseded by 0005
- Date: 2026-12-24
- Revises: ADR-0001 (the "signed ad hoc, for this Mac only" consequence)

## Context

The source is public (MIT) and the owner wants others to download and use the app.
macOS blocks downloaded apps that are not notarized until the user allows them in
System Settings. Notarization needs a Developer ID certificate, which the owner's
paid Apple developer account can issue. MountMate is distributed the same way
(its release scripts, read 2026-12-24).

## Decision

- Sign with Developer ID and the hardened runtime, notarize, staple, and offer a
  zip on GitHub Releases. `release.sh` does it; `release.sh publish` uploads.
- Sign and notarize through the Apple account logged in to Xcode, with a certificate
  that Apple manages. No certificate file or password is stored for this project.
- The app identifier becomes `com.gimwa.disk-switch` and stays that way.
- Build for Apple silicon and Intel.
- No automatic updates, Homebrew or disk image for now.

## Consequences

- The signature shows the account holder's legal name to everyone who inspects it.
- The new identifier makes macOS ask again for permission to control Finder, and
  "Open at Login" has to be switched on again.
- The hardened runtime needs the Apple Events entitlement to ask Finder.
- The Intel build is compiled but has not been run on an Intel Mac.
- Releases can only be made on a Mac where Xcode is logged in to the owner's account.
