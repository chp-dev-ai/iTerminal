#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
output="$(pwd -P)/dist"
app="$output/iTerminal.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
image_name="iTerminal-$version-local.dmg"

staging="$(mktemp -d "$output/iterminal-package.XXXXXX")"
contents="$staging/contents"
mount_point="$staging/mounted"
image="$staging/$image_name"
mounted=false
cleanup() {
    if "$mounted"; then
        hdiutil detach "$mount_point" >&2 || return 1
    fi
    rm -rf "$staging"
}
trap cleanup EXIT

mkdir "$contents" "$mount_point"
ditto "$app" "$contents/iTerminal.app"
ln -s /Applications "$contents/Applications"
hdiutil create -srcfolder "$contents" -volname iTerminal -fs HFS+ -format UDZO "$image" >&2
hdiutil verify "$image" >&2
hdiutil attach "$image" -readonly -nobrowse -mountpoint "$mount_point" >&2
mounted=true
codesign --verify --strict "$mount_point/iTerminal.app"
test -x "$mount_point/iTerminal.app/Contents/MacOS/iTerminal"
test "$(readlink "$mount_point/Applications")" = /Applications
hdiutil detach "$mount_point" >&2
mounted=false

mv -f "$image" "$output/$image_name"
printf '%s\n' "$output/$image_name"
