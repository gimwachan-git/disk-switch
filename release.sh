#!/bin/sh
# Makes build/DiskSwitch-<version>.zip: signed with Developer ID, notarized, stapled.
# "./release.sh publish" uploads that zip to GitHub Releases afterwards.
# Signing and notarization use the Apple account that is logged in to Xcode;
# there is no certificate or password to set up.
set -eu
cd "$(dirname "$0")"
fail() { echo "FAIL: $*" >&2; exit 1; }
team=6J7P3G3PJS
app=build/DiskSwitch.app
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
build=$(plutil -extract CFBundleVersion raw Info.plist)
id=$(plutil -extract CFBundleIdentifier raw Info.plist)
zip=build/DiskSwitch-$version.zip
tag=v$version
notes=docs/releases/$version.md
# What the zip was made from, so that publish cannot upload an outdated one.
sources() { find Sources Resources Info.plist DiskSwitch.entitlements build.sh -type f ! -name .DS_Store | sort | xargs shasum | shasum; }

if [ "${1:-}" = publish ]; then
    [ -f "$zip" ] || fail "run ./release.sh first"
    [ -f "$notes" ] || fail "write $notes first"
    [ "$(cat "$zip.sources")" = "$(sources)" ] || fail "the sources changed after $zip was made"
    [ -z "$(git status --porcelain)" ] || fail "commit the changes first"
    [ "$(git rev-parse -q --verify "$tag^{commit}")" = "$(git rev-parse HEAD)" ] || fail "tag this commit $tag first"
    [ -n "$(git ls-remote origin "refs/tags/$tag")" ] || fail "push the tag $tag first"
    exec gh release create "$tag" "$zip" --verify-tag --title "DiskSwitch $version" --notes-file "$notes"
fi

./verify.sh
[ "$(lipo -archs "$app/Contents/MacOS/DiskSwitch" | tr ' ' '\n' | sort | xargs)" = "arm64 x86_64" ] || fail "not built for both processor types"

# Xcode signs and notarizes archives, so wrap the app in one.
work=build/release
archive=$work/DiskSwitch.xcarchive
rm -rf "$work" "$zip" "$zip.sources"
mkdir -p "$archive/Products/Applications"
cp -R "$app" "$archive/Products/Applications/"
codesign --force --options runtime --entitlements DiskSwitch.entitlements --sign - "$archive/Products/Applications/DiskSwitch.app"
info=$archive/Info.plist
plutil -create xml1 "$info"
plutil -insert ArchiveVersion -integer 2 "$info"
plutil -insert CreationDate -date "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$info"
plutil -insert Name -string DiskSwitch "$info"
plutil -insert SchemeName -string DiskSwitch "$info"
plutil -insert ApplicationProperties -json "{\"ApplicationPath\":\"Applications/DiskSwitch.app\",\"Architectures\":[\"arm64\",\"x86_64\"],\"CFBundleIdentifier\":\"$id\",\"CFBundleShortVersionString\":\"$version\",\"CFBundleVersion\":\"$build\",\"SigningIdentity\":\"\",\"Team\":\"$team\"}" "$info"
options=$work/options.plist
plutil -create xml1 "$options"
plutil -insert method -string developer-id "$options"
plutil -insert destination -string upload "$options"
plutil -insert signingStyle -string automatic "$options"
plutil -insert teamID -string "$team" "$options"

echo "Sending to Apple for notarization"
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" -exportPath "$work/upload" \
    -allowProvisioningUpdates > "$work/upload.log" 2>&1 || { tail -20 "$work/upload.log"; fail "upload"; }

# The export fails until Apple has finished; it usually takes a few minutes.
tries=60
until xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$work/notarized" > "$work/notarized.log" 2>&1; do
    tries=$((tries - 1))
    [ "$tries" -gt 0 ] || { tail -20 "$work/notarized.log"; fail "not notarized after 30 minutes"; }
    rm -rf "$work/notarized"
    sleep 30
done
done_app=$work/notarized/DiskSwitch.app
codesign --verify --strict "$done_app"
xcrun stapler validate "$done_app"
spctl --assess --type execute --verbose "$done_app"
ditto -c -k --keepParent "$done_app" "$zip"
sources > "$zip.sources"
echo "RELEASE OK: $zip"
