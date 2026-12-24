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
home volume as neither ejectable nor unmountable.

Gaps: MountMate's own buttons were not tested. No code was copied from any project.
