# 0003 — Ask Finder which volumes can be disconnected

- Status: Accepted
- Date: 2026-12-24
- Supersedes: ADR-0002 (the "lock the home volume" part; "never force" stays)

## Context

ADR-0002 locked the home volume with a check of our own (which volume holds the
home folder). The owner rejected it: the app must behave like Finder without
invented logic.

Checked 2026-12-24: public volume flags are the same for `External` and GIMWA, and
the open-source eject tools we read use only those flags. Finder's scripting
property `ejectable` does tell them apart: `External` false, GIMWA true.
Details: [survey](../research/2026-12-menu-bar-disk-tools.md).

## Decision

- Ask Finder for `ejectable` of every disk. False shows a lock, true a switch.
- Without an answer the row has no control, and nothing is unmounted.
- The home folder check is removed. Unmounts stay the system default, never forced.

## Consequences

- The app needs permission to control Finder (macOS asks once). Without it,
  mounted volumes cannot be disconnected; the menu links to the setting.
- Finder knows a new volume about a second late, so its switch appears then.
- An update to macOS may change Finder's answer; we follow it.
