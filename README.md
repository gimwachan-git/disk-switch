# DiskSwitch (磁盘开关)

A macOS menu bar app with one switch per external volume: on = mounted, off = unmounted.

## Why

Finder can eject an external disk, but it cannot bring it back: for that you open Disk Utility or replug the cable. I wanted both in the menu bar, one switch per disk. The tools I found did much more than that, or something else, so I made a small one that does only this and leaves the rules to Finder.

## What it does

- State comes from Disk Arbitration events, so it follows Finder and Disk Utility.
- A volume that Finder does not let you eject (such as the one with your home folder) shows a lock. macOS asks once for permission to control Finder.
- The disk icon is an outline when off, solid when on, and an outline with a bolt when it cannot be switched.
- On macOS 27 or later (Apple silicon) the switches can also be in Control Center, one per disk: edit Control Center, add DiskSwitch's "Disk" and choose the disk. The icon shows two letters of its name.
- To save space, hide the menu bar icon: right-click it and turn off "Show in Menu Bar". Open the app again to see the list.
- A ring around the disk icon shows how full the volume is; point at the icon for the percentage.
- A disk you switch off stays off after a restart, as long as the app opens at login. Plugging a disk in again always connects it.
- Looks for a new version once a day and says so under the disks; one click on "Update" downloads it, installs it and reopens the app.
- Right-click the menu bar icon for "Show in Menu Bar", "Check for Updates…", "Open at Login" and "Quit".
- Unmounts are never forced: a volume in use stays connected and the row says so.
- Internal disks, EFI partitions and disk images are not listed.

The UI follows the system language: English, Simplified Chinese or Japanese (English otherwise). To try one: add `-AppleLanguages "(ja)"` to a command below.

## Install

Download the zip from [Releases](https://github.com/gimwachan-git/disk-switch/releases/latest), unzip it and move `DiskSwitch.app` to Applications. Needs macOS 14 or later, Apple silicon or Intel. From 0.5.0 on the app updates itself; an older one has to be replaced by hand once.

On first use, allow DiskSwitch to control Finder: it asks Finder which disks can be ejected.

## Build it yourself

Build and install: `./build.sh install` (needs Xcode or its Command Line Tools; the first build downloads [Sparkle](https://sparkle-project.org), which does the updating). It ends with a look at what macOS does with the installed app (`./verify-install.sh`). macOS shows the Control Center switches only for a build signed with a certificate: `SIGN="<certificate name>" ./build.sh install`.

Check: `./verify.sh`, or `./verify.sh <volume>` to also switch that volume (it must start unmounted, and ends unmounted). Terminal checks, using the same code as the menu:
`build/DiskSwitch.app/Contents/MacOS/DiskSwitch --list | --set <name> on|off | --watch <seconds> | --snapshot <file.png> [hover]`

License: [MIT](LICENSE). Sparkle has its own [license](https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE), included in the app.
