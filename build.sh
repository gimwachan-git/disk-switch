#!/bin/sh
# Builds build/DiskSwitch.app; "./build.sh install" also copies it to /Applications.
# SIGN=<certificate name> signs with a certificate: macOS shows the Control Center switch only then.
set -eu
sign=${SIGN:--}
cd "$(dirname "$0")"
sparkle=$(./sparkle.sh)
app=build/DiskSwitch.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp -R Resources/*.lproj Resources/AppIcon.icns Resources/*.png "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
xcode=$(xcode-select -p)
toolchain=$xcode/Toolchains/XcodeDefault.xctoolchain
sdk=$(xcrun --sdk macosx --show-sdk-path)
# The Control Center extension; it needs macOS 27, so there is no Intel slice.
controls=$app/Contents/PlugIns/DiskSwitchControls.appex
rm -rf build/intents
mkdir -p "$controls/Contents/MacOS" "$controls/Contents/Resources" build/intents
cp -R Resources/*.lproj "$controls/Contents/Resources/"
cp Controls/Info.plist "$controls/Contents/"
for key in CFBundleShortVersionString CFBundleVersion; do
    plutil -insert "$key" -string "$(plutil -extract "$key" raw Info.plist)" "$controls/Contents/Info.plist"
done
# One symbol per pair of letters takes a while, so they are made again only after a change to icon.swift.
symbols=build/symbols-$(shasum icon.swift | cut -c 1-12)
if [ ! -f "$symbols/Assets.car" ]; then
    rm -rf build/symbols-* build/Controls.xcassets
    mkdir -p build/symbols-new
    swift icon.swift symbols build/Controls.xcassets
    xcrun actool build/Controls.xcassets --compile build/symbols-new --platform macosx \
        --minimum-deployment-target 27.0 --output-format human-readable-text --warnings --errors
    mv build/symbols-new "$symbols"
fi
cp "$symbols/Assets.car" "$controls/Contents/Resources/"
# macOS finds intents through a description made from values that the compiler writes out.
python3 -I -c 'import json, sys; print(json.dumps(json.load(open(sys.argv[1]))["constValueProtocols"]))' \
    "$toolchain/usr/share/swift/SwiftConstantValues/AppIntents.json" > build/intents/protocols.json
const_values="-whole-module-optimization -Xfrontend -const-gather-protocols-file -Xfrontend build/intents/protocols.json"
# describe_intents <module> <macOS version> <bundle> <source>...
describe_intents() {
    module=$1 version=$2 bundle=$3
    shift 3
    printf '%s\n' "$@" > "build/intents/$module.sources"
    echo "build/intents/$module.swiftconstvalues" > "build/intents/$module.values"
    xcrun appintentsmetadataprocessor --output "$bundle/Contents/Resources" --toolchain-dir "$toolchain" \
        --module-name "$module" --sdk-root "$sdk" --xcode-version "$(xcodebuild -version | awk 'END { print $3 }')" \
        --platform-family macOS --deployment-target "$version" --target-triple "arm64-apple-macos$version" \
        --source-file-list "build/intents/$module.sources" --swift-const-vals-list "build/intents/$module.values" \
        --force --quiet-warnings > "build/intents/$module.log" 2>&1 || { cat "build/intents/$module.log"; exit 1; }
    [ -f "$bundle/Contents/Resources/Metadata.appintents/extract.actionsdata" ] || { cat "build/intents/$module.log"; echo "no intents in $bundle"; exit 1; }
}
controls_sources="Controls/Controls.swift Sources/DiskIntents.swift Sources/DiskStore.swift Sources/SwitchMemory.swift Sources/Finder.swift"
swiftc -O -target arm64-apple-macos27.0 $controls_sources -parse-as-library -application-extension \
    -module-name DiskSwitchControls -Xlinker -e -Xlinker _NSExtensionMain $const_values \
    -emit-const-values-path build/intents/DiskSwitchControls.swiftconstvalues -o "$controls/Contents/MacOS/DiskSwitchControls" & controls_build=$!
# One slice per processor type, compiled side by side.
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macos14.0" Sources/*.swift -module-name DiskSwitch $const_values \
        -emit-const-values-path "build/intents/DiskSwitch-$arch.swiftconstvalues" \
        -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "build/DiskSwitch-$arch" & eval "$arch=\$!"
done
wait "$arm64"; wait "$x86_64"; wait "$controls_build"
mv build/intents/DiskSwitch-arm64.swiftconstvalues build/intents/DiskSwitch.swiftconstvalues
describe_intents DiskSwitch 14.0 "$app" Sources/*.swift
describe_intents DiskSwitchControls 27.0 "$controls" $controls_sources
lipo -create build/DiskSwitch-arm64 build/DiskSwitch-x86_64 -output "$app/Contents/MacOS/DiskSwitch"
rm build/DiskSwitch-arm64 build/DiskSwitch-x86_64
# Only a sandboxed app needs Sparkle's XPC services; headers are for compiling.
framework=$app/Contents/Frameworks/Sparkle.framework
cp -R "$sparkle/Sparkle.framework" "$framework"
for part in XPCServices Headers PrivateHeaders Modules; do rm -rf "$framework/$part" "$framework/Versions/B/$part"; done
cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
# Inside out: each signature covers what it contains.
for part in "$framework/Versions/B/Autoupdate" "$framework/Versions/B/Updater.app" "$framework"; do
    codesign --force --options runtime --sign "$sign" "$part"
done
codesign --force --options runtime --entitlements Controls/Controls.entitlements --sign "$sign" "$controls"
if [ "$sign" = - ]; then codesign --force --sign - "$app"
else codesign --force --options runtime --entitlements DiskSwitch.entitlements --sign "$sign" "$app"; fi
if [ "${1:-}" = install ]; then
    pkill -x DiskSwitch || true
    rm -rf /Applications/DiskSwitch.app
    cp -R "$app" /Applications/
    # In the background: the owner keeps the focus.
    open -g /Applications/DiskSwitch.app
    # macOS may go on running or showing parts of the app that was there before.
    ./verify-install.sh
fi
