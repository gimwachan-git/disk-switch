#!/bin/sh
# Updates test copies of the built app from a server on this Mac.
# Nothing shows on the screen: the "new version" only writes a file when it is started,
# and a throwaway key signs it, because the real one makes the keychain ask the owner.
set -eu
cd "$(dirname "$0")"
sparkle=$PWD/$(./sparkle.sh)
# On the internal disk, home folder included: for programs on an external disk macOS asks
# the owner after every build, and the installer waits until somebody answers.
work=$(cd "$(mktemp -d)" && pwd -P)
[ "$(df "$work" | awk 'END { print $1 }')" = "$(df /Applications | awk 'END { print $1 }')" ] || { echo "FAIL: $work is not on the internal disk" >&2; exit 1; }
base=com.gimwa.disk-switch.test
mkdir -p "$work/feed" "$work/home/Library/Caches"

cat > "$work/key.swift" <<'S'
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
try! Data(key.rawRepresentation.base64EncodedString().utf8).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print(key.publicKey.rawRepresentation.base64EncodedString())
S
swiftc "$work/key.swift" -o "$work/key"
public=$("$work/key" "$work/test-key")

port=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
python3 -I -m http.server "$port" --bind 127.0.0.1 --directory "$work/feed" > "$work/server.log" 2>&1 & server=$!
trap 'kill $server 2>/dev/null || true
    pkill -f "^$work/" || true
    for t in install cancel changed; do defaults delete $base.$t >/dev/null 2>&1 || true; rm -rf "$HOME/Library/Caches/$base.$t"; done
    rm -rf "$work"' EXIT

# run <test> <mode>: an old version finds the new one; its steps go to a log.
run() {
    t=$1 dir=$work/$1 feed=$work/feed/$1
    fail() { echo "FAIL: $t: $*" >&2; cat "$dir/log" >&2; exit 1; }
    mkdir -p "$dir/new" "$feed"
    app=$dir/DiskSwitch.app new=$dir/new/DiskSwitch.app
    cp -R build/DiskSwitch.app "$app"
    # macOS would register the copy's extension and give the owner's Control Center switches to it.
    rm -rf "$app/Contents/PlugIns"
    plutil -replace CFBundleIdentifier -string "$base.$t" "$app/Contents/Info.plist"
    plutil -replace SUPublicEDKey -string "$public" "$app/Contents/Info.plist"
    plutil -replace SUFeedURL -string "http://localhost:$port/$t/appcast.xml" "$app/Contents/Info.plist"
    plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$app/Contents/Info.plist"
    cp -R "$app" "$new"
    codesign --force --sign - "$app" 2>/dev/null
    # The new version: the same app, with a program that leaves a mark instead of an icon.
    plutil -replace CFBundleShortVersionString -string 99.0.0 "$new/Contents/Info.plist"
    plutil -replace CFBundleVersion -string 99000 "$new/Contents/Info.plist"
    printf '#include <stdio.h>\nint main(void) { FILE *f = fopen("%s/reopened", "w"); if (f) fclose(f); return 0; }\n' "$dir" > "$dir/mark.c"
    cc "$dir/mark.c" -o "$new/Contents/MacOS/DiskSwitch"
    codesign --force --sign - "$new" 2>/dev/null
    ditto -c -k --keepParent "$new" "$feed/DiskSwitch.zip"
    "$sparkle/bin/generate_appcast" --ed-key-file "$work/test-key" \
        --download-url-prefix "http://localhost:$port/$t/" "$feed" > "$dir/log" 2>&1 || fail "no update feed"
    [ "$t" != changed ] || printf x >> "$feed/DiskSwitch.zip"

    CFFIXED_USER_HOME="$work/home" "$app/Contents/MacOS/DiskSwitch" --update "$2" > "$dir/log" 2>&1 & pid=$!
    for _ in $(seq 80); do
        [ ! -f "$dir/reopened" ] || break
        kill -0 $pid 2>/dev/null || [ "$t" != changed ] || break
        sleep 0.5
    done
    kill $pid 2>/dev/null || true
    version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
    if [ "$t" = changed ]; then
        grep -q '^failed' "$dir/log" || fail "a changed download was not refused"
        [ "$version" != 99.0.0 ] || fail "a changed download was installed"
        echo "ok: refuses a download that was changed after signing"
        return
    fi
    [ "$version" = 99.0.0 ] || fail "the new version is not installed"
    [ -f "$dir/reopened" ] || fail "the new version was not opened"
    if [ "$t" = cancel ]; then
        grep -A1 '^downloading' "$dir/log" | grep -q '^available' || fail "not offered again after a cancel"
        echo "ok: a cancelled update stays on offer and installs later"
    else
        echo "ok: finds, downloads, installs and reopens the new version"
    fi
}
(run install install) & a=$!
(run cancel cancel) & b=$!
(run changed install) & c=$!
result=0
wait $a || result=1; wait $b || result=1; wait $c || result=1
[ $result = 0 ] && echo "UPDATE OK"
exit $result
