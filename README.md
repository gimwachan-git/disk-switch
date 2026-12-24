# DiskSwitch (磁盘开关)

A macOS menu bar app with one switch per external volume: on = mounted, off = unmounted.

- State comes from Disk Arbitration events, so it follows Finder and Disk Utility.
- The volume that holds the home folder shows a lock and cannot be disconnected.
- Unmounts are never forced: a volume in use stays connected and the row says so.
- Internal disks, EFI partitions and disk images are not listed.

Build and install: `./build.sh install` (needs Xcode or its Command Line Tools).

Check: `./verify.sh` (see `CLAUDE.md`). Terminal checks, using the same code as the menu:
`build/DiskSwitch.app/Contents/MacOS/DiskSwitch --list | --set <name> on|off | --watch <seconds> | --snapshot <file.png>`
