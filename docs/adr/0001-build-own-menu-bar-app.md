# 0001 — Build our own menu bar app

- Status: Accepted
- Date: 2026-12-24

## Context

The owner wants to mount and unmount external volumes from the menu bar. Of the
GitHub tools surveyed, MountMate fits best and was installed, but the owner found
it annoying to look at and asked for an own app. Ejectify is mainly automatic,
SSD Park handles one drive at a time, DiskOnDemand has no license.
Survey: [2026-12 menu bar disk tools](../research/2026-12-menu-bar-disk-tools.md).

## Decision

Write a small native app (Swift, SwiftUI `MenuBarExtra`, no dependencies) that
shows external volumes only, one row and one switch each.

State and actions go through Apple's Disk Arbitration framework.

## Consequences

- The list follows Finder and Disk Utility through events, without polling.
- We maintain it: a macOS update can break it, and there are no automatic updates.
- Signed ad hoc, so it is for this Mac only.
