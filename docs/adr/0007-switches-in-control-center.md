# 0007 — Put the switches in Control Center

- Status: Accepted
- Date: 2026-12-25

## Context

The owner wants the switches in Control Center, to save space in the menu bar. macOS allows
an app only toggles and buttons there, not our list with rings
([research](../research/2026-12-control-center-controls.md)). The owner chose one toggle per
disk with a hidden menu bar icon, over keeping the icon, and over one button that opens the list.

## Decision

- One control, added once per disk; the user picks the disk. It shows the name, the state and
  the disk icon, and one click connects or disconnects.
- The right-click menu can hide the menu bar icon. The app keeps running; opening it again
  shows the list, with the icon there for as long as the list is open.
- The control reads the state from Disk Arbitration. Switching runs in the app, through the
  same code as the list, so it is never forced and Finder still decides (ADR-0002, ADR-0003).

## Consequences

- The controls need macOS 27, the first version that lets a control run its action in the app.
  The rest of the app still works from macOS 14.
- The app now contains a sandboxed extension, signed and notarized with it.
- With the icon hidden, a new version is noticed only when the list is opened.
- The used space is not visible in Control Center.
- A click while the app is not running starts it.
