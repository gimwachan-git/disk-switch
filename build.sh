#!/bin/sh
# Builds build/DiskSwitch.app; "./build.sh install" also copies it to /Applications.
set -eu
cd "$(dirname "$0")"
app=build/DiskSwitch.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R Resources/*.lproj "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
swiftc -O -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o "$app/Contents/MacOS/DiskSwitch"
codesign --force --sign - "$app"
if [ "${1:-}" = install ]; then
    pkill -x DiskSwitch || true
    rm -rf /Applications/DiskSwitch.app
    cp -R "$app" /Applications/
    open /Applications/DiskSwitch.app
fi
