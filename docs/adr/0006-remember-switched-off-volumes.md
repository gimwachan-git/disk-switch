# 0006 — Keep switched-off volumes off after a restart

- Status: Accepted
- Date: 2026-12-25

## Context

The owner switched disks off, restarted, and found them on again: macOS mounts every
connected disk when it starts. The owner asked for the switches to be remembered.
macOS has a setting for this, `noauto` in `/etc/fstab`, but changing it needs an
administrator password every time a switch is used. Refusing mounts through Disk
Arbitration would also refuse mounts the user makes in Finder or Disk Utility.

## Decision

- Remember a volume (by UUID) when it is switched off in the app.
- The first time macOS mounts it after a restart, disconnect it again: the same way as the
  switch does, so never forced and only if Finder lets it be ejected.
- Forget it when it is mounted again in any way, or unplugged. A disk that is plugged in
  again connects as usual.

## Consequences

- The app must run: without "Open at Login" nothing is disconnected until it is opened.
- The disk is connected for a few seconds after login.
- If a program already uses the disk by then, it stays connected and the row says so.
- Volumes unmounted elsewhere, such as in Disk Utility, are not remembered.
