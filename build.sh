#!/bin/sh
# Builds build/DiskSwitch.app; "./build.sh install" also copies it to /Applications.
set -eu
cd "$(dirname "$0")"
app=build/DiskSwitch.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R Resources/*.lproj Resources/AppIcon.icns Resources/*.png "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
# One slice per processor type, compiled side by side.
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macos14.0" Sources/*.swift -o "build/DiskSwitch-$arch" & eval "$arch=\$!"
done
wait "$arm64"; wait "$x86_64"
lipo -create build/DiskSwitch-arm64 build/DiskSwitch-x86_64 -output "$app/Contents/MacOS/DiskSwitch"
rm build/DiskSwitch-arm64 build/DiskSwitch-x86_64
codesign --force --sign - "$app"
if [ "${1:-}" = install ]; then
    pkill -x DiskSwitch || true
    rm -rf /Applications/DiskSwitch.app
    cp -R "$app" /Applications/
    open /Applications/DiskSwitch.app
fi
