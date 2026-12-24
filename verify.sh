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
if python3 -I -c 'import glob,re,sys; sys.exit(not any(re.search("[\u3040-\u30ff\u4e00-\u9fff]", open(f).read()) for f in glob.glob("Sources/*.swift")))'; then fail "untranslated text in Sources"; fi
echo "ok: en, zh-Hans and ja have the same texts"

./build.sh
codesign --verify --strict build/DiskSwitch.app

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
./verify-update.sh
echo "VERIFY OK"
