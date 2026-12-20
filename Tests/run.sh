#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/PipTests.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R Source/{Achoo.wav,Baby.mesh,Pets,Portraits} "$app/Contents/Resources/"
sed 's/local.pip.friends/local.pip.motiontests/;s/<string>Pip<\/string>/<string>PipTests<\/string>/' Source/Info.plist > "$app/Contents/Info.plist"
swiftc -D PIP_TESTS -O -module-cache-path "${TMPDIR:-/tmp}/pip-module-cache" Source/{Pond,LoadGuard,Birds,Family,Popover,Companion}.swift Source/main.swift Tests/Checks.swift -o "$app/Contents/MacOS/PipTests"
codesign --force -s - "$app"
"$app/Contents/MacOS/PipTests" "$@"
if [[ "${1:-}" == --all ]]; then
    "$app/Contents/MacOS/PipTests" --bench
fi
