# Menu bar disk tools on GitHub

Checked 2026-12-24 (GitHub API, READMEs, parts of the MountMate source).

| Project | Manual mount/unmount | License, activity | Verdict |
|---|---|---|---|
| [MountMate](https://github.com/homielab/mountmate) | yes | MIT, 545 stars, 6.12 on 2026-12-20 | closest; installed and rejected by the owner as too cluttered |
| [Ejectify](https://github.com/nielsmouthaan/ejectify-macos) | mainly automatic, on sleep / display off | MIT per README, 600 stars | wrong focus |
| [SSD Park](https://github.com/AroonKumarr/macos-ssd-park) | yes, one target drive at a time | MIT, 0 stars, created 2026-12-05 | too new, one drive |
| [DiskOnDemand](https://github.com/GabrielDelepine/DiskOnDemand) | yes, by its description | no license, no README | not usable |

MountMate 6.12 details: "Protect" skips a volume only in bulk and automatic
unmounts; its row still shows a red Unmount button. macOS reports the owner's
home volume as neither ejectable nor unmountable, but it reports exactly the same
for GIMWA, which unmounts fine (`NSWorkspace.getFileSystemInfo` and `URLResourceValues`,
checked 2026-12-24). These flags cannot tell which volume is safe to disconnect.

## MountMate 6.12 menu, as seen by the owner

Owner's screenshot, saved 2026-12-24:

![MountMate menu](images/mountmate-6.12-menu.png)

- **Header**: logo and name, then six icon buttons: collapse, eject (dimmed),
  a red round eject button, settings, a spinner, and a red power button.
- **Section title**: "External Disks".
- **Disk rows**: named after the hardware ("BIWIN NV 3500 1TB Media",
  "PHD 3.0 Silicon-Power M..."), with an expand arrow, a usage ring (blue; red on
  the nearly full disk), used/total text and a red eject button. The eject button
  is dimmed on the BIWIN disk, which holds the home volume.
- **Expanded disk**: shows the "EFI" partition with a blue Mount button, a
  "APFS Container • disk7" heading, and the volume "External" one level deeper
  with a red Unmount button.
- The list scrolls: three disks do not fit once one is expanded.

Compared with what the owner needs:

- Volume names (`External`, `GIMWA`) are hidden behind hardware names. The two
  Silicon-Power disks have the same truncated name and differ only by size.
- System details (EFI, APFS container) take rows but are never needed.
- Red is used for ordinary actions, and the home volume gets an Unmount button.
- DiskSwitch instead shows one row per volume, by volume name, with one switch,
  and a lock on the home volume.

## How to know what may be ejected

Checked 2026-12-24 on macOS 27.2.1.

- [MacTools](https://github.com/mactools-app/MacTools),
  [CoverFlowFinder](https://github.com/elliotttate/CoverFlowFinder) and
  [FinderSearch](https://github.com/zeusinsight/FinderSearch) offer eject when a volume
  is removable, ejectable or not internal. By that rule `External` would be offered.
- Finder's scripting dictionary has `ejectable` for disks. It returned false for
  `External` and true for GIMWA. It needs the Automation permission and knows a new
  volume about a second after the mount.
- No source found that explains how Finder decides.

## Gaps

MountMate's own buttons were not tested. No code was copied from any project.
