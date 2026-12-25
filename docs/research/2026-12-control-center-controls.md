# Control Center controls on macOS

Verified 2026-12-25 with the macOS 27.2 SDK (interfaces of WidgetKit, SwiftUI and AppIntents), Apple's documentation, and a small sandboxed test program.

## What an app may add

- Two kinds only: a toggle (title, icon, state text) or a button. No list, ring, popover or slider. macOS 26 or later.
- The user adds a control in Control Center's gallery, or puts it straight into the menu bar. An app cannot add one itself.
- One kind of control can be added several times with different settings (`AppIntentControlConfiguration`), for example one per disk.
- The icon has to be a symbol: an SF Symbol or a custom one from an asset catalog.
- An app refreshes its controls with `ControlCenter.shared.reloadAllControls()`.

## Where the work happens

- Controls live in a WidgetKit extension, which must be sandboxed.
- Reading: inside the sandbox, Disk Arbitration lists the external volumes and whether they are mounted (tested).
- Switching: the sandbox profile (`application.sb`) allows mounting and unmounting only in the app's own folders, and the extension cannot ask Finder.
- From macOS 27 an intent can be sent to the main app: `allowedExecutionTargets = .main`. Earlier systems have no such setting.
- Building without an Xcode project: `swiftc -emit-const-values-path`, then `appintentsmetadataprocessor` writes `Metadata.appintents`, in the app and in the extension.

## Not closed

- Whether the larger sizes show the name with our control.

## Sources

- <https://developer.apple.com/documentation/widgetkit/creating-controls-to-perform-actions-across-the-system>
- <https://developer.apple.com/documentation/widgetkit/controlcenter>
- <https://developer.apple.com/documentation/appintents/intentexecutiontargets>
- <https://developer.apple.com/videos/play/wwdc2026/345/>

## Seen on macOS 27.2 (2026-12-25)

After installing, `chronod` logs "Requested to add extension, but purging instead because we shouldn't cache it"
for our extension. Registering it again or adding Xcode's `DT…` keys to its `Info.plist` changes nothing. The check
behind the message (read in ChronoCore) accepts Apple's extensions, ones already in use and a few other cases;
a newly added one from someone else is not read in advance. The message is harmless: the control did appear in the
gallery the same day, with the right disks to choose from.

First clicks in Control Center worked, with two findings:

- A switch jumped back to its old position while its disk was still disconnecting. The log shows why: a second
  disk had just finished, the app then called `reloadAllControls()`, and that read the first disk as still
  connected. The system reads a switch again by itself after its action, so the app now asks for a reload only
  for changes made elsewhere, and never while a disk is being switched. The system also delays reloads (15 s
  seen), so asking less often matters.
- The small size shows only the icon, so two disks look the same. The name needs a larger size: Control-click the
  control and choose one ([Apple](https://support.apple.com/guide/mac-help/mchl50f94f8f/mac)). Not yet tried with ours.
  The icon now has two letters of the name (ADR-0008). Symbols cannot be put together while the app runs, so every
  pair is its own symbol: about 6 KB each in `Assets.car` (vector plus six small bitmaps that `actool` always adds),
  35 s to compile all 2666.
