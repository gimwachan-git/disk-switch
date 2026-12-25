# DiskSwitch — Overview

## Goal (one sentence)

A macOS menu bar app that lets the owner connect and disconnect external volumes with one switch each, without opening Disk Utility.

## Project Parameters (why the process is this weight)

- **Participants / co-location**: one owner plus an AI agent
- **Feedback loop**: seconds (`./build.sh`, then `--list`)
- **Failure cost**: internal tool, with one costly mistake: disconnecting the volume that holds the home folder
- **Regulation / contract**: none
- **Lifetime & scale**: years, one Mac, no growth expected

> Process weight: light. `sop-specify` is cut (rules live in `CLAUDE.md`), no CI;
> `./verify.sh` is the gate and covers the one costly mistake.

## Scope (in)

- List external volumes, mounted or not
- One switch per volume: mount / unmount
- A volume switched off stays off after the Mac restarts (ADR-0006)
- The same switches in Control Center, and a menu bar icon that can be hidden (ADR-0007, ADR-0008)
- Offer to disconnect only what Finder lets the owner eject
- UI in English, Simplified Chinese and Japanese, following the system language
- A signed and notarized zip on GitHub Releases (ADR-0004)
- Right click on the menu bar icon: show or hide the icon, check for updates, open at login (off until the owner turns it on) and quit
- Updates: found, downloaded and installed inside the list (ADR-0005)

## Out of Scope (for now)

Each is a decision; write an ADR first.

- Eject (power down) of whole disks
- Forced unmount
- Network shares, disk images, internal disks
- Automatic unmount on sleep or idle, keyboard shortcuts
- Unlocking encrypted volumes with a password prompt
- Homebrew, a disk image installer
- Installing updates without a click, release notes inside the app

## Open Questions (to decide)

None yet.
