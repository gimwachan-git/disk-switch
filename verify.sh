#!/bin/sh
# The gate. "./verify.sh <volume>" also switches that (unmounted) volume.
set -eu
cd "$(dirname "$0")"
bin=build/DiskSwitch.app/Contents/MacOS/DiskSwitch
fail() { echo "FAIL: $*" >&2; exit 1; }
state() { "$bin" --list | grep -F " $1 " | awk '{ print $(NF-1) }'; }

# Every language has the same texts, and no text is left in the code.
keys() { plutil -convert json -o - "$1" | python3 -I -c 'import json,sys; print("\n".join(sorted(json.load(sys.stdin))))'; }
for lang in zh-Hans ja; do
    for f in Localizable InfoPlist; do
        [ "$(keys Resources/en.lproj/$f.strings)" = "$(keys Resources/$lang.lproj/$f.strings)" ] || fail "$lang $f.strings differs from en"
    done
done
if python3 -I -c 'import glob,re,sys; sys.exit(not any(re.search("[\u3040-\u30ff\u4e00-\u9fff]", open(f).read()) for f in glob.glob("Sources/*.swift") + glob.glob("Controls/*.swift")))'; then fail "untranslated text in Sources"; fi
echo "ok: en, zh-Hans and ja have the same texts"

./build.sh
codesign --verify --strict build/DiskSwitch.app

# Without these, macOS ignores the Control Center switch or refuses to run it.
controls=build/DiskSwitch.app/Contents/PlugIns/DiskSwitchControls.appex
codesign --verify --strict "$controls"
codesign -d --entitlements - --xml "$controls" 2>/dev/null | grep -q app-sandbox || fail "the Control Center extension has no sandbox"
for bundle in build/DiskSwitch.app "$controls"; do
    for name in SwitchDisk ChooseDisk DiskEntity DiskQuery; do
        grep -q "\"$name\"" "$bundle/Contents/Resources/Metadata.appintents/extract.actionsdata" || fail "$bundle does not describe $name"
    done
done
for icon in disk.on disk.off disk.on.a disk.off.9 disk.on.aw disk.off.b1; do
    xcrun assetutil --info "$controls/Contents/Resources/Assets.car" | grep -q "\"Name\" : \"$icon\"" || fail "no icon $icon"
done
echo "ok: the Control Center extension is complete"
# At the same time as the rest: it uses copies of the app and no disks.
./verify-update.sh > build/verify-update.log 2>&1 & update_test=$!

# A volume that was switched off stays off after a restart. The restart is pretended, and
# the volume is a small disk image, so no real disk is touched.
image=build/restart-test.dmg
test_volume=DiskSwitchTest$$
restart() { "$bin" --restart-test "$@" > build/restart.txt; grep "^$test_volume " build/restart.txt; }
# A reload during a slow switch in Control Center makes that switch jump back.
reloads() { [ "$(sed -n 's/^reloads //p' build/restart.txt)" = "$1" ] || fail "Control Center reloads: $2 ($(cat build/restart.txt))"; }
expect() { [ "$(echo "$2" | cut -d" " -f2)" = "$1" ] || fail "restart test: $3 (got: $2)"; }
hdiutil create -quiet -size 20m -fs APFS -volname "$test_volume" -ov "$image" 2>/dev/null
defaults delete com.gimwa.disk-switch.test >/dev/null 2>&1 || true
image_disk=$(hdiutil attach -noautoopen "$image" 2>/dev/null | awk 'NR==1 { print $1 }')
end_restart_test() { hdiutil detach -quiet "$image_disk" || true; defaults delete com.gimwa.disk-switch.test >/dev/null 2>&1 || true; rm -f "$image"; }
trap end_restart_test EXIT
expect on "$(restart 1)" "a volume never switched off was disconnected"
expect off "$(restart 1 "$test_volume" off)" "did not switch off"
reloads 0 "its own switch reloaded all of them"
diskutil quiet mount "$test_volume"
expect off "$(restart 2)" "still connected after a restart"
reloads 2 "expected one for the disk and one for its disconnection"
diskutil quiet mount "$test_volume"
expect on "$(restart 2)" "disconnected again without a restart"
expect on "$(restart 3)" "disconnected although it was switched on again elsewhere"
expect off "$(restart 3 "$test_volume" off)" "did not switch off"
expect on "$(restart 3 "$test_volume" on)" "did not switch on"
expect on "$(restart 4)" "disconnected although it was switched on"
expect off "$(restart 4 "$test_volume" off)" "did not switch off"
diskutil quiet mount "$test_volume"
mount=$(diskutil info "$test_volume" | sed -n 's/^ *Mount Point: *//p')
(cd "$mount" && exec sleep 30) & holder=$!
sleep 1
expect on "$(restart 5)" "a volume in use was disconnected"
kill "$holder"; wait "$holder" 2>/dev/null || true
trap - EXIT
end_restart_test
echo "ok: switches keep their position over a restart"
echo "ok: Control Center is told about changes from elsewhere, not about its own"

home=$(df "$HOME" | awk 'NR==2 { sub("/dev/", "", $1); print $1 }')
if "$bin" --list | grep -q "^$home "; then
    "$bin" --list | grep -q "^$home .* on locked" || fail "home volume $home is not locked"
    name=$(diskutil info "$home" | sed -n 's/^ *Volume Name: *//p')
    if "$bin" --set "$name" off; then fail "unmount of the home volume was not refused"; fi
    "$bin" --list | grep -q "^$home .* on locked" || fail "home volume state changed"
    echo "ok: home volume is locked and refuses to disconnect"
fi

if [ $# -eq 1 ]; then
    v=$1
    [ "$(state "$v")" = off ] || fail "$v must be connected and unmounted first"
    trap 'kill "${holder:-}" 2>/dev/null || true; wait 2>/dev/null || true; "$bin" --set "$v" off >/dev/null 2>&1 || true' EXIT
    "$bin" --set "$v" on
    [ "$(state "$v")" = on ] || fail "$v did not mount"
    mount=$(diskutil info "$v" | sed -n 's/^ *Mount Point: *//p')
    (cd "$mount" && exec sleep 60) & holder=$!
    sleep 1
    if "$bin" --set "$v" off; then fail "$v was unmounted while in use"; fi
    [ "$(state "$v")" = on ] || fail "$v went away while in use"
    kill "$holder"; wait "$holder" 2>/dev/null || true
    "$bin" --set "$v" off
    [ "$(state "$v")" = off ] || fail "$v did not unmount"
    echo "ok: $v mounts, refuses while in use, unmounts"
    # A change made by another program must arrive without a refresh.
    "$bin" --watch 8 > build/watch.txt & watcher=$!
    sleep 2; diskutil mount "$v" >/dev/null; diskutil unmount "$v" >/dev/null
    wait "$watcher"
    grep -q "$v on " build/watch.txt || fail "outside mount was not noticed"
    tail -1 build/watch.txt | grep -q "$v off" || fail "outside unmount was not noticed"
    if grep -vq "$v o" build/watch.txt; then fail "the $v row disappeared during a change"; fi
    echo "ok: follows changes made by other programs"
fi
wait "$update_test" || { cat build/verify-update.log; fail "updates"; }
grep "^ok" build/verify-update.log
echo "VERIFY OK"
