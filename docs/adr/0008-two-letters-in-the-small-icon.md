# 0008 — Show two letters of the disk in Control Center

- Status: Accepted
- Date: 2026-12-25

## Context

The small size of a control shows only its icon, so the switches of two disks look the same;
the owner could not tell them apart. Larger sizes have room for the name, but take the space
that ADR-0007 wants to save. Control Center takes only symbols as icons, so a disk's own icon
from Finder cannot be shown. With one letter, tried first, many names still look alike; the
owner asked for two.

## Decision

The icon in Control Center has two letters (A–Z) or digits above the disk: the first of the
first two words of the name (Backup 1: B1), or the first two of a single word. A name with only
one keeps that one; a name without any keeps the plain disk.

## Consequences

- Every pair needs its own symbol in both states: 2666 symbols, about 15 MB. The app grows
  to 19 MB and the download from 1.5 MB to about 7.5 MB.
- `build.sh` makes them with `icon.swift` and keeps them in `build/`; only a change to
  `icon.swift` makes them again (about half a minute). They are not kept in git.
- Disks whose names give the same two letters still look the same in the small size.
