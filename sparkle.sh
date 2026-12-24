#!/bin/sh
# Puts Sparkle (the updater, MIT) into vendor/ once, from its GitHub release, and prints its folder.
set -eu
cd "$(dirname "$0")"
version=2.11.1
sha256=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
dir=vendor/Sparkle-$version
if [ ! -d "$dir" ]; then
    mkdir -p vendor
    curl -sfL -o "$dir.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz"
    [ "$(shasum -a 256 "$dir.tar.xz" | cut -d' ' -f1)" = "$sha256" ] || { echo "FAIL: wrong checksum for $dir.tar.xz" >&2; exit 1; }
    mkdir "$dir.tmp"
    tar -xJf "$dir.tar.xz" -C "$dir.tmp"
    mv "$dir.tmp" "$dir"
    rm "$dir.tar.xz"
fi
echo "$dir"
