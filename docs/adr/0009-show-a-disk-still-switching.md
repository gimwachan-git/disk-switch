# 0009 — Show a disk that is still switching in Control Center

- Status: Accepted
- Date: 2026-12-26

## Context

A disk takes from half a second to several seconds to connect or disconnect. The owner uses the
small size, which shows only the icon, and saw no sign that a switch was at work.

Apple's guidelines for controls ask for one: "Update the contents of a control to accurately
reflect the state and show if an action is still in progress." WidgetKit has no state for it on a
toggle, though: a toggle has two positions, each with a text and an icon. The app cannot redraw a
switch during its action either: the system reads a switch when the action returns, and a reload
asked for in between reads the disk where it still is (seen on 2026-12-25: the switch jumped
back).

What Control Center keeps of a switch is the look of both positions, made when it last read the
switch. At a press it uses that again and asks the extension only after the action has ended
(`docs/research/2026-12-control-center-controls.md`). So from a press until the next reading it
shows the other position as it was made before the press. The owner saw that on 2026-12-26: a
symbol put in the other position appeared while the disk switched.

Apple describes an animation that runs for as long as an action takes for a button only: a label
"while its action is performed" for `ControlWidgetButton`, and in the guidelines "For control
buttons with actions that have a duration, animate indefinitely while the action performs"; for a
toggle they ask only to "animate the transition between both on and off states". A repeating
symbol effect on the other position of our toggle plays all the same: after a first try with a
progress symbol of Apple's the owner first reported a still symbol and later said that it had
moved. That is what the owner saw; the log shows nothing of it.

## Decision

The other position of a switch that can be pressed shows the disk still switching: the icon the
app already has in the menu bar, a disk half off and half on with the bolt between the halves,
and the text "Connecting…" or "Disconnecting…". The icon is one more symbol of our own
(`disk.switching`), without letters. Its bolt fills from the bottom to the top, again and again:
the bolt is four variable layers of the symbol, and the switch plays Apple's variable colour
effect on it. The position the disk is in looks as before. No timer, and no state of our own:
the effect runs for as long as Control Center shows that position, and when the system has read
the switch again, the other position is made anew.

## Consequences

- While a disk switches, its two letters are not shown.
- Where the effect does not play, the symbol is whole, bolt included: that is how it is drawn
  without the effect.
- Whether the bolt fills in the real Control Center is not seen yet. What the owner saw move was
  a symbol of Apple's.
- A disk can switch in half a second, less than one filling of the bolt may take. Nothing here
  sets the speed.
- The extension's icon file changes. After an install Control Center keeps the file of the build
  before open (seen after the first build with this symbol; it was restarted, with the owner's
  consent). What it draws for the new symbol until then was not looked at, and an update through
  Sparkle was not tried. `verify-install.sh` reports a file of another size.
- A switch without a disk, and one whose disk is not plugged in, cannot be pressed and do not change.
- A switch pressed again during the switch is expected to show the position it had before, until the
  switch has ended, if the system changes the position at every press. Not seen.
- This rests on behaviour Apple does not describe. Should macOS show the other position at another
  time, a connected disk would look as if it were disconnecting, with a bolt that fills. Apple names
  one such time, a control marked as private on a locked device, which this one is not.
