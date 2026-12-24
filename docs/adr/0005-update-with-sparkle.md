# 0005 — Update the app from inside its list, with Sparkle

- Status: Accepted
- Date: 2026-12-25
- Supersedes: ADR-0004 (the "no automatic updates" part)

## Context

The owner wants automatic updates, with the notice, the download and the installation
all in the same UI. macOS has no updater for apps outside the App Store. Sparkle is the
usual open source one; 2.11.1 (checked 2026-12-25) allows an app to replace its windows.

## Decision

- Use Sparkle 2.11.1 with our own user driver (`Sources/Updater.swift`), which shows every
  step in a section under the disks. The section is folded unless there is something to show.
- Check once a day and only show an "Update" button. Nothing is downloaded before the user
  presses it; then the app downloads, installs and reopens by itself.
- "Check for Updates…" in the right-click menu shows its answer in the same section.
- The feed is `appcast.xml`, attached to the latest GitHub release next to the zip.
- Updates are signed with a key of our own. The private half is only in the owner's login
  keychain (account `disk-switch`); the public half is in `Info.plist`.

## Consequences

- This is the first dependency. `sparkle.sh` fetches it with a fixed checksum; it is not in git.
- The app grows from about 1 MB to about 4 MB.
- The app asks GitHub for the feed once a day. No system profile is sent.
- Every release needs `appcast.xml`; without it, checks fail for everyone. `release.sh` ensures it.
- The private key needs a backup. If it is lost, installed copies may not accept new versions.
- 0.4.3 has no updater, so its users replace the app by hand once.
