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
- <https://developer.apple.com/documentation/appintents/intentexecutiontargets/main>
- <https://developer.apple.com/documentation/appintents/appintent/supportedmodes>
- <https://developer.apple.com/documentation/appintents/liveactivityintent>
- <https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities>
- <https://developer.apple.com/design/human-interface-guidelines/controls>
- <https://developer.apple.com/videos/play/wwdc2024/10157/>
- <https://developer.apple.com/documentation/widgetkit/controlwidgetbutton/init(action:label:actionlabel:)>
- <https://developer.apple.com/documentation/technologyoverviews/annotating-custom-sf-symbols>
- <https://developer.apple.com/documentation/symbols/variablecolorsymboleffect>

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

Later the same day both switches turned into blank white circles. `verify-update.sh` makes copies of the app under
other bundle identifiers, each with the extension under its real one. macOS registered those copies and gave the
extension to one of them; the switches then belonged to an app that was already deleted. The test copies now have no
extension. The wrong entries were removed with `lsregister -u <path>`, and `lsregister -f /Applications/DiskSwitch.app`
gave the extension back; switches placed in between have to be added again. Only a Mac that runs the tests is affected.

New switches stayed blank too, for a second reason. `ControlCenter` draws the symbols itself and keeps the extension's
`Assets.car` open for as long as it runs. After the app was replaced it still used the old file and logged
`No image named 'disk.on.aw' found in asset catalog`, although a new process found the symbol in the installed app.
`lsof -p <ControlCenter>` showed the old, deleted file (22 KB instead of 15.6 MB); it was gone after a restart of
`ControlCenter`. Logging in again should do the same. Open: an update that adds or renames symbols may show blank
switches until the next login. 0.6.0 is the first public version with switches, so installing it is not affected.

The picker was empty while the app was not running. 0.6.0 has this fault. The likely cause, which no log line shows:
macOS then runs `DiskQuery` in the extension, although it allows only `.main`, and our code answered with no disks
there. The extension now lists all external disks itself; it cannot ask Finder, so a disk that must stay connected is
listed too, and the app refuses to switch it. Not confirmed: the owner has not opened the picker without the app since.
The owner accepts that (2026-12-25): no rule of our own hides it there.

### Does macOS start the app for a switch?

Yes, seen twice: macOS 27.2, this Mac, 0.6.1 (15) signed for development, late on 2026-12-25. The log of the first
time (the second, at 23:44:52, is under "A switch pressed again" below):

- 23:22:16.419, `DiskSwitch[84255]`: `App termination approved`. The owner had quit the app from its menu.
- 23:23:24.273, `chronod`: `Performing control action with the intent`, for a switch in Control Center.
- 23:23:24.278, `linkd`: `[com.apple.appintents:AppLifecycle] Asking launcher to open com.gimwa.disk-switch
  (background=YES, audioSession=NO, coldLaunch=YES, …)`.
- 23:23:24.297, `launchd`: `Successfully spawned DiskSwitch[68609] because launch job demand`.
- 23:23:24.548, `DiskSwitch[68609]`: `Invoking SwitchDisk.perform()`; `SwitchDisk.perform() finished` at
  23:23:25.295. A second switch, pressed at 23:23:24.889, ran in the same process and finished at 23:23:25.602.

Neither action logged a failure, and the app went on running. The log hides which disk and which position; that
both disks came on is what the other session reported. Two times on one Mac are not a promise: Apple does not
describe this. What Apple says (read 2026-12-25):

- `IntentExecutionTargets.main`: "The system performs the intent or query in the main app process." Neither the
  documentation nor the macOS 27.2 interface of AppIntents says what happens when the app is not running.
- WWDC26 session 345: without a setting the system picks the process itself, "if the app is already running, it
  prefers the app, and if not, it launches the extension"; `allowedExecutionTargets` "overrides" that. Starting the
  app is not mentioned.
- If the guess about the empty picker is right, `.main` is not always followed: `DiskQuery` allows only `.main`.
- Ways that Apple documents for running in the app: `LiveActivityIntent` ("the system launches your app process
  without opening the app"), which macOS does not have; `AudioPlaybackIntent`, which is for audio; and
  `supportedModes` with `.foreground`, which brings the app to the front. None fits a switch in the background.

So the app has no start logic of its own. If macOS ever runs `SwitchDisk` in the extension, it now fails with
"DiskSwitch is not running" instead of reporting success without doing anything; that was not seen in Control Center,
only in the terminal check, so whether Control Center would show the text is open. ADR-0007 lists "a click while the
app is not running starts it" as a consequence; the log above is the first time it was seen.

### A switch without a disk

The owner added a third switch and chose no disk; it showed the letters "CA". The log of the same evening:

- 23:22:33.396, `ControlCenter`: `Added: Control(ControlIdentifier(469DC803-…), …)`.
- 23:22:43.184, `DiskSwitchControls`: `Prepared disk to DiskEntity(nil))`, while it made the switch for the
  setting that this control had from 23:22:42 (intent hash -4891091124272602291).
- 23:23:25.292, `chronod`: `Performing control action with the intent` for that hash, then `Action failure: …
  LNActionExecutorErrorDomain Code=2010`; `ControlCenter`: `Failed to perform action for 469DC803-…`. In the app,
  `PerformAction` began at 23:23:25.305 and ended at .309 with no `Invoking SwitchDisk.perform()`. What 2010
  stands for is not known.

The letters came from our code: without a disk it showed the words "Choose a disk" in place of the name, and the
icon took its letters from those words like from a name (the check below prints `disk.on.ca` for the old code).
The Chinese and Japanese words have no such letters, so only English showed them. Now only a chosen disk gets letters,
and a switch without a disk is disabled the way an unplugged one is; the gallery shows the plain disk too. Whether a
disk is chosen decides, not its name: a disk called "Choose a disk" keeps "CA". Not confirmed in Control Center yet.
The log has `isDisabled: true` or `false` in the `Found template?` line of a control, which may be a way to read it.

### A switch pressed again while its disk is switching

The owner pressed one switch several times in a row, with the build installed at 23:39:30. The log, all for the
intent hash 279905730959228320 and the app process 80466:

- 23:44:52.851, `chronod`: `Performing control action with the intent`. The app was not running; it had logged
  `Terminating` at 23:44:21.665. `linkd` asked for it at .863 (`coldLaunch=YES`), `launchd` started it at .900, and
  `Invoking SwitchDisk.perform()` came at 23:44:53.195: the second time macOS started the app for a press.
- 23:44:53.371, `diskarbitrationd`: `queued solicitation, … kind = disk unmount`; 23:44:57.020: `unmounted disk, …
  success`.
- Eight more presses from 23:44:54.564 to 23:44:55.631. For three of them `SwitchDisk.perform() finished` came 1 ms
  after `Invoking SwitchDisk.perform()` (23:44:54.579, 55.040 and 55.515), and `chronod` logged `Reload live control
  … for reason: interaction` right after each (54.624, 55.070, 55.543), about two seconds before the disk was gone.
  The other five finished together with the first press, from 23:44:57.028 to .054.

The log hides which position each press asked for, and nothing recorded what the switch showed. The code explains
the three: `switchDisk` answered at once, as done, whenever the disk already was where the press wanted it, and a disk
that is still disconnecting is still connected. Apple: "The system queries for the state of a control when
`perform()` returns; finish all actions and save all state data before it returns"
([Creating controls](https://developer.apple.com/documentation/widgetkit/creating-controls-to-perform-actions-across-the-system)).
So the system read the switch while the disk was still connected.

Now a press that arrives while the disk is switching starts nothing and returns, without an error, when that switch
has ended; the system then reads where the disk really is, also when the switch failed. Nothing is queued: a disk
that was disconnected stays so. The wait is per disk, so other disks are not held up. Apple says nothing about
presses that overlap, about what a switch shows between a press and its answer, or about a `perform()` that throws.
Seen once for a failure (23:23:25.310, the switch without a disk): after `Action failure` the system reloaded that
control too (`Reload live control … for reason: interaction` at .354). Not confirmed in Control Center yet.

### A disk that is still switching

The owner tried the build installed at 00:02 on 2026-12-26 in the small size: three presses of one switch, one at
a time. All worked (`SwitchDisk.perform()` took 3.2 s, 0.8 s and 0.5 s), and nothing on the switch showed that it
was at work.

What Apple offers:

- The guidelines for controls: "Update the contents of a control to accurately reflect the state and show if an
  action is still in progress." And: "Use symbol animations to highlight state changes. For control toggles, animate
  the transition between both on and off states. For control buttons with actions that have a duration, animate
  indefinitely while the action performs and stop animating when the action is complete." They point to
  `SymbolEffect` ([Controls](https://developer.apple.com/design/human-interface-guidelines/controls)).
- WidgetKit (interface of macOS 27.2) has no state for an action in progress. `ControlWidgetToggle` takes `isOn`, a
  label and `valueLabel: (Bool) -> View`; `controlWidgetStatus` and `controlWidgetActionHint` are texts, and the
  small size shows no text.
- Nothing found, in the documentation, in WWDC24 session 10157 or in a search of the forums, on what a switch shows
  between a press and the end of its action, or on a toggle of another app that plays a symbol effect.

What the system does, as far as it can be read without Control Center:

- The symbols that WidgetKit exports (`WidgetKit.tbd` in the SDK, demangled) include
  `ControlTemplateToggle.init(title:subtitle:on:off:…)` and
  `ControlTemplateToggle.Option.init(value:action:icon:tint:status:actionHint:)`: the template of a switch holds the
  text, icon and tint of both positions. A `ControlArchive` has templates and a state, and `copyWithState(_:)`. An
  icon (`WidgetAuxiliaryViewMetadata.Graphic`) has `symbolEffects`.
- The log of the first press; the other two have the same order:
  - 00:05:28.704, `ControlCenter`: `Asked to perform control action`.
  - 00:05:28.720, `ControlCenter`: `View model changed`, `Evaluating cached control template for reason: Archive
    changed`, `Found template? Yes, … isDisabled: false, current state: <private>`.
  - 00:05:28.721, `chronod`: `Performing control action with the intent`; `SwitchDisk.perform()` ran from .778 to
    00:05:31.936.
  - 00:05:31.942, `ControlCenter`: `Toggle control action succeeded`; 31.970, `chronod`: `Reload live control … for
    reason: interaction`; 31.983: `getControlTemplates(1)` request, the first time the extension is asked since the
    press; 00:05:32.112, `ControlCenter`: `View model changed`.

So from a press until the reload, Control Center has only the template made before the press, and a state. That it
shows the other position of that template is not in the log (the state is `<private>`); it fits the switch that
jumped back on 2026-12-25, which had left its position before its action ended.

First try, in the build installed at 00:25 on 2026-12-26: the other position of a switch that can be pressed had
the system symbol `progress.indicator` with `.symbolEffect(.variableColor.iterative)`. The log has three presses
with that build: 01:08:45, a disk disconnecting (3.6 s from the press to `Toggle control action succeeded`), and
01:28:19 and 01:28:23, both a disk connecting (3.2 s and 2.6 s). `ControlCenter` logged nothing about a symbol, an
effect or an animation around any of them.

What the owner saw in the real Control Center, as passed on in the group; none of it is in the log:

- After the first press: "a still loading symbol".
- Later the same night, when told that a switch cannot play the animation: "the turning symbol before did move".

The two do not agree, and which press showed it moving is not known. The later one is taken as what holds: the
effect on the other position of a toggle does play in the real Control Center. So:

- A press shows the other position of the template made before it. Seen with both builds, at least for a disk
  disconnecting.
- A repeating symbol effect on that position plays, at least some of the time. It is not the symbol that kept it
  from playing the first time: drawn off screen with a variable value of 0 and of 1, `progress.indicator` differs,
  so it has the layers that this effect animates.

An earlier guess in this note, that the system plays a repeating effect only while a button is in its active state,
does not hold. What it was built on is still true, but says less than it seemed to:

- Apple describes an animation for as long as an action takes for a button only. `ControlWidgetButton` has
  `init(action:label:actionLabel:)` with `actionLabel: (Bool) -> View`: "Use the action label to additionally
  customize the appearance of this control button while its action is performed"
  ([documentation](https://developer.apple.com/documentation/widgetkit/controlwidgetbutton/init(action:label:actionlabel:))).
  `ControlWidgetToggle` has nothing like it. The sentence of the guidelines about animating "indefinitely while the
  action performs" is about buttons; for toggles they ask to "animate the transition between both on and off states".
- `ChronoUIServices`, the system library that draws controls (exported symbols, read with `dyld_info -exports`):
  the model of a button, `ControlInstanceButton.ViewModel`, has `isAnimating`. The model of a toggle,
  `ControlInstanceToggle.ViewModel`, has `state`, `on`, `off` and `icon`, and nothing for an action in progress.
- An effect belongs to the icon of a position, though: the icon in a template has `symbolEffects` (above), and
  `ControlCenter` sets `ControlIconViewParameters.allowsSymbolEffects` from a setting of its own,
  `chronoControlIconAllowsSymbolEffects`, whose default in the binary is true (disassembly of `ControlCenter`,
  macOS 27.2.1). That fits an effect that plays for as long as its position is shown. Nothing found says so.
- WWDC24 session 10157 has no word on animation. Two forum threads that a search returned could not be read.

Then the owner asked for the icon that the app already has in the menu bar, a disk half off and half on with the
bolt, and for the bolt to fill from the bottom to the top while the disk switches. The icon came first, in the
build installed at 01:45 (ADR-0009, proposed): one more symbol of our own, `disk.switching`, drawn by `icon.swift`
from the same shapes, without letters, with "Connecting…" or "Disconnecting…" as its text. The owner pressed twice
(01:51:34 and 01:51:40, both a disk disconnecting) and saw that icon, without an animation: that build had none.

#### The bolt that fills

Apple's way to light up a symbol part by part is the variable colour effect, and it needs a symbol made for it:

- "Variable color animations affect only symbols containing variable color layers." "For cumulative animations,
  each layer's opacity remains changed until the end of the animation cycle." `nonReversing`: "An effect that
  doesn't reverse each time it repeats." `dimInactiveLayers`: "An effect that dims inactive layers"
  ([VariableColorSymbolEffect](https://developer.apple.com/documentation/symbols/variablecolorsymboleffect)).
- A symbol of our own gets such layers through notes in its SVG file: "A symbol must have multiple layers defined
  for variable color to work." Each path names its layer in every way of drawing (`class="monochrome-0
  multicolor-0:tintColor hierarchical-0:primary"`), and "the annotation data for variable color appears as the
  `-sfsymbols-variable-threshold` attribute on each rendering mode's style". For four layers Apple's example has
  0.76, 0.51, 0.26 and 0.0: none is lit at 0, one above 0, two from 26 %, three from 51 %, all from 76 %
  ([Annotating custom SF Symbols](https://developer.apple.com/documentation/technologyoverviews/annotating-custom-sf-symbols)).
  Apple's app writes these notes; it is not on this Mac, so `icon.swift` writes them.

What `icon.swift` does now: `disk.switching` has five paths. Four are the bolt, cut across, the top part first, with
Apple's four values, so the bottom part is the first to light up; the fifth is the two halves of the disk, with no
value, so it never dims. The switch plays `.symbolEffect(.variableColor.cumulative.nonReversing.dimInactiveLayers)`
on that icon: the bolt fills from the bottom, starts again, and is never hidden.

Measured off screen, with the symbol compiled by `actool` and drawn by `NSImage(symbolName:bundle:variableValue:)`:

- The version of the template matters. With `Template v.3.0`, which the other symbols have, the notes are ignored:
  the picture is the same at every value. With `Template v.4.0` the picture changes at Apple's values: all four
  parts dim at 0, one lit at 0.1 and 0.25, two at 0.26 and 0.5, three at 0.51 and 0.75, all at 0.76 and 1.
- Drawn without a value, the symbol is the same picture as at 1: the whole icon. That is what shows when no effect
  plays.
- Parts that only touch leave a line: against the symbol in one piece, the rows of the three cuts lack up to 64 of
  255 at 16, 20 and 24 points. So each part reaches 6 units of the drawing (620 wide) into the one below; then at
  most 13 of 255 are missing at those sizes, at 2x. The price: where two dim parts overlap they are a little
  lighter, a thin line that can be seen enlarged.

Not known, for the owner to look at in Control Center:

- Whether the bolt fills there. The effect that the owner saw move was on a symbol of Apple's; ours has not been
  in Control Center yet. Also how fast it is: a disk can switch in half a second, and nothing here sets the speed.
- How the icon and its bolt look in the small size, and whether it shows for a disk connecting too.
- What a second press during the switch shows. Expected: the position from before the first press.
- Whether macOS shows the other position at any other time. The guidelines name one: for a control marked as
  privacy sensitive on a locked device "the system redacts the title and value, and displays the symbol in its off
  state". Ours is not marked. `chronod` also saves a placeholder after every reload; what that shows is not known.
- Whether Control Center has the new symbol right after an install. It keeps the icon file of the build before
  open: after the install of 01:45 it was restarted, with the owner's consent, and `verify-install.sh` then found
  the installed file in it (run again at 02:30). The file changes again with the bolt in parts.

Not tried: reading the template that `chronod` saves, in the extension's container under
`Data/SystemData/com.apple.chrono/controls/`. macOS may ask before one program reads the data of another.

## Checks that came out of this (2026-12-25)

- `./verify.sh` runs the picker and a switch the way the extension does without the app (`--without-app`). Against
  the code of 0.6.0 both fail: an empty picker, and a switch that reports success.
- `./verify.sh` compiles `verify-controls.swift` with the sources of the extension and asks what a switch shows:
  without a disk, in the gallery, with a disk and with an unplugged one. Against the code of 0.6.0 it fails for
  the first two (`disk.on.ca`, and it can be pressed). Since 2026-12-26 it also asks for the text and icon of both
  positions, for a connected and a disconnected disk, and whether each text is in `Localizable.strings`. Against a
  copy without the look of a disk still switching it fails four times, and against a copy with another icon name
  too (`off progress.indicator, Disconnecting…` in place of `off disk.switching, Disconnecting…`); with a text typed
  differently it fails too. The gate also looks for `disk.switching` in the extension's icon file; the same line
  run on the icon file of the build before finds none. It cannot see what Control Center draws.
- For the bolt that fills, `verify-controls.swift` draws `disk.switching` from the built extension off screen, at
  five rising values and without one: every step has to light up a part that lies higher than the one before, and
  the picture without a value has to be the whole icon. It fails on the build of 01:45, whose bolt is one piece, on
  a symbol with the notes but `Template v.3.0` (both light up nothing), and on a symbol with the four values the
  other way round (`rows of the parts: [34, 43, 53, 62]`, from the top). The gate also looks for the effect in
  `Controls/Controls.swift`; that line fails on the code of 01:45. Neither can tell whether Control Center plays it.
- `./verify.sh` presses a switch twice (`--press-twice`) on a disk image of its own: to connect it, then back while
  it is still connecting. Against the code before the fix it fails (`second press, off: returned before the end of
  the switch`); a version that carried out the second press after the wait fails too. Further down, where the gate
  asks Finder, it does the same to disconnect, once with the disk in use. Those two go through the same lines; they
  were not tried against the old code.
- `./verify-install.sh` looks at what macOS does with the installed app, after `./build.sh install`: where the
  extension is registered, which app the log names for it, and whether the running app, the running extension and
  the icon file open in `ControlCenter` are the installed ones. It compares file numbers from `lsof` with the
  installed files, and only reports. The icon file is compiled once and copied into every build, so an earlier one
  of the same size counts as the same icons.
