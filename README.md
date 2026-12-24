# DiskSwitch (磁盘开关)

A macOS menu bar app with one switch per external volume: on = mounted, off = unmounted.

- State comes from Disk Arbitration events, so it follows Finder and Disk Utility.
- A volume that Finder does not let you eject (such as the one with your home folder) shows a lock. macOS asks once for permission to control Finder.
- A ring around the disk icon shows how full the volume is; point at the icon for the percentage.
- Right-click the menu bar icon for "Open at Login" and "Quit".
- Unmounts are never forced: a volume in use stays connected and the row says so.
- Internal disks, EFI partitions and disk images are not listed.

The UI follows the system language: English, Simplified Chinese or Japanese (English otherwise). To try one: add `-AppleLanguages "(ja)"` to a command below.

Build and install: `./build.sh install` (needs Xcode or its Command Line Tools).

Check: `./verify.sh`, or `./verify.sh <volume>` to also switch that volume (it must start unmounted, and ends unmounted). Terminal checks, using the same code as the menu:
`build/DiskSwitch.app/Contents/MacOS/DiskSwitch --list | --set <name> on|off | --watch <seconds> | --snapshot <file.png> [hover]`

License: [MIT](LICENSE).
