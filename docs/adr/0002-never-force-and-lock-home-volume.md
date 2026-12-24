# 0002 — Never force an unmount, and lock the home volume

- Status: Superseded by 0003 (the lock part; "never force" stays)
- Date: 2026-12-24

## Context

The owner's home folder is on the external volume `External`. Disconnecting it
would break the login session and could lose data. A forced unmount can lose
data on any volume that is in use.

The owner wants the app to behave like Finder. Finder shows no eject button next
to `External` (owner's screenshot), but the public system flags are the same for
`External` and GIMWA, so the app cannot read this from macOS (checked 2026-12-24,
see [the survey](../research/2026-12-menu-bar-disk-tools.md)).

## Decision

- The volume that holds the home folder, the system or this app shows a lock
  instead of a switch. The check runs again right before every unmount.
- Unmounts use the system default and are never forced. If a volume is in use it stays connected, and the
  row says so.

## Consequences

- The lock is the only rule of our own; everything else follows macOS.
- A volume in use needs its programs closed first; the app does not name them.
- Other volumes that programs depend on are not locked, only refused while busy.
