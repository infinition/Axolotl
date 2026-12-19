#!/bin/bash
set -euo pipefail
version=9e9dcbe4f05e322a35e818c256b3e960c3a74f28
checksum=cc5825008976847b899f012bab27ebc80c2107fe34f5cace71fdc8468a847a2c
cache="$PWD/.build/media-$version"
mkdir -p "$cache/src" "$1/Frameworks" "$1/Resources"
if ! test -s "$cache/source.tar.gz"; then
  curl -fsSL --retry 3 "https://codeload.github.com/ungive/mediaremote-adapter/tar.gz/$version" -o "$cache/download"
  mv "$cache/download" "$cache/source.tar.gz"
fi
echo "$checksum  $cache/source.tar.gz" | shasum -a 256 -c -
tar -xzf "$cache/source.tar.gz" -C "$cache/src" --strip-components=1
cmake -S "$cache/src" -B "$cache/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
cmake --build "$cache/build" --target MediaRemoteAdapter --parallel 4
ditto "$cache/build/MediaRemoteAdapter.framework" "$1/Frameworks/MediaRemoteAdapter.framework"
cp "$cache/src/bin/mediaremote-adapter.pl" "$1/Resources/"
cp "$cache/src/LICENSE" "$1/Resources/MediaRemoteAdapter-LICENSE"
