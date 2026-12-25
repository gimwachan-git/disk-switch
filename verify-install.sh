#!/bin/sh
# What macOS does with the installed app; ./verify.sh sees only what was built.
# It only reads: macOS started these processes, so the owner decides about ending one.
# "./verify-install.sh registration" leaves the running processes out, for when the
# installed app is not the build at hand.
set -eu
id=com.gimwa.disk-switch
app=/Applications/DiskSwitch.app
controls=$app/Contents/PlugIns/DiskSwitchControls.appex
result=0
not_ready() { echo "NOT READY FOR THE OWNER: $*"; result=1; }

# The switches belong to the copy of the app that macOS has registered the extension for.
# In another copy they stop working, and they turn blank once that copy is deleted.
places() { pluginkit -m -A -D -v -i "$id.controls" 2>/dev/null | awk -F '\t' 'NF > 3 { print $NF }'; }
if [ "${1:-}" != registration ]; then
    [ -d "$controls" ] || { not_ready "$controls is not installed"; exit 1; }
    # macOS registers the extension a moment after the app is opened.
    for _ in 1 2 3 4 5 6 7 8 9 10; do [ -z "$(places)" ] || break; sleep 0.5; done
    [ -n "$(places)" ] || not_ready "macOS has not registered the Control Center extension"
    ! codesign -dv "$app" 2>&1 | grep -q '^Signature=adhoc' ||
        not_ready "the installed build is not signed with a certificate, so macOS does not show its switches (SIGN=<certificate name> ./build.sh install)"
fi
others=$(places | grep -vxF "$controls" || true)
[ -z "$others" ] || not_ready "the Control Center extension is registered in another copy of the app:" $others

# ControlCenter and chronod name the app with every extension they load: <app>::<extension>.
owners=$(/usr/bin/log show --last 10m --style compact --predicate "eventMessage CONTAINS \"::$id.controls\"" 2>/dev/null |
    grep -Eo "[A-Za-z0-9.-]+::$id\.controls" | sort -u | grep -vxF "$id::$id.controls" || true)
[ -z "$owners" ] || not_ready "in the last 10 minutes macOS loaded the Control Center extension for another app:" $owners

if [ "${1:-}" = registration ]; then
    [ "$result" != 0 ] || echo "ok: the Control Center extension is registered for no other copy of the app"
    exit "$result"
fi

# Replacing the app ends neither the extension nor ControlCenter: they go on with the files they
# have open, which are then the deleted ones of the build before.
# files <pid> <end of path>: "<device> <file number> <size>" of each such file the process has open.
files() {
    lsof -a -p "$1" -F Disn 2>/dev/null | awk -v end="$2" '
        /^f/ { device = size = node = "" }
        /^D/ { device = substr($0, 2) } /^s/ { size = substr($0, 2) } /^i/ { node = substr($0, 2) }
        /^n/ && substr($0, length($0) - length(end) + 1) == end { print device, node, size }'
}
installed() { stat -f '0x%Xd %i %z' "$1"; }
started() { LC_ALL=C ps -o lstart= -p "$1" | sed 's/ *$//'; }

for pid in $(pgrep -x DiskSwitch || true); do
    files "$pid" "" | grep -qxF "$(installed "$app/Contents/MacOS/DiskSwitch")" ||
        not_ready "the app that runs is not the installed one (process $pid, started $(started "$pid"))"
done
for pid in $(pgrep -x DiskSwitchControls || true); do
    files "$pid" "" | grep -qxF "$(installed "$controls/Contents/MacOS/DiskSwitchControls")" ||
        not_ready "the Control Center extension still runs an earlier build (process $pid, started $(started "$pid"))"
done
# The icons are compiled once and copied into every build, so an earlier file of the same size
# has the same icons. Not having the file open is fine: ControlCenter opens it when it draws.
icons=$controls/Contents/Resources/Assets.car
for pid in $(pgrep -x ControlCenter || true); do
    for size in $(files "$pid" /DiskSwitchControls.appex/Contents/Resources/Assets.car | grep -vxF "$(installed "$icons")" | awk '{ print $3 }'); do
        if [ "$size" = "$(stat -f %z "$icons")" ]; then
            echo "note: ControlCenter has the icon file of an earlier build open; it has the same size, so the same icons"
        else
            not_ready "ControlCenter draws with the icons of an earlier build ($size bytes, installed: $(stat -f %z "$icons")); that lasts until it restarts or the owner logs in again"
        fi
    done
done
[ "$result" != 0 ] || echo "ok: macOS uses the installed build: registration, running app and extension, icons in ControlCenter"
exit "$result"
