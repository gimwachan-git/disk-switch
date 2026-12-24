# 0002 — Never force an unmount, and lock the home volume

- Status: Proposed
- Date: 2026-12-24

## Context

The owner's home folder is on the external volume `External`. Disconnecting it
would break the login session and could lose data. A forced unmount can lose
data on any volume that is in use.

## Decision

- The volume that holds the home folder, the system or this app shows a lock
  instead of a switch. The check runs again right before every unmount.
- Unmounts are never forced. If a volume is in use it stays connected, and the
  row says so.

## Consequences

- A volume in use needs its programs closed first; the app does not name them.
- Other volumes that programs depend on are not locked, only refused while busy.
