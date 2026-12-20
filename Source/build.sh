#!/bin/bash
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/Pip.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp Pip.icns Achoo.wav Baby.mesh "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
cp -R Pets Portraits "$app/Contents/Resources/"
swiftc -target "$(uname -m)-apple-macosx14.0" -O -file-prefix-map "$PWD"=Source -module-cache-path "${TMPDIR:-/tmp}/pip-module-cache" Pond.swift LoadGuard.swift Birds.swift Popover.swift Family.swift Companion.swift main.swift -o "$app/Contents/MacOS/Pip"
codesign --force -s - "$app"
codesign --verify --strict --deep "$app"
ditto -c -k --keepParent --norsrc "$app" ../Pip.zip
ditto "$app" ../Pip.app
