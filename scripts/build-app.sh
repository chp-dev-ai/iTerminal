#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

if [ "$#" -ne 1 ]; then
    printf 'Usage: %s vMAJOR.MINOR.PATCH\n' "$0" >&2
    exit 1
fi

tag="$1"
if ! git check-ref-format "refs/tags/$tag" ||
    ! printf '%s\n' "$tag" | LC_ALL=C grep -Eq '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'; then
    printf 'Invalid version tag: %s. Expected vMAJOR.MINOR.PATCH.\n' "$tag" >&2
    exit 1
fi

if ! tag_commit="$(git rev-parse --verify --quiet "refs/tags/$tag^{commit}")"; then
    printf 'Version tag %s is missing. Fetch it before building.\n' "$tag" >&2
    exit 1
fi
if [ "$tag_commit" != "$(git rev-parse HEAD)" ]; then
    printf 'Version tag %s does not point to HEAD. Check it out before building.\n' "$tag" >&2
    exit 1
fi

version="${tag#v}"
app="$PWD/dist/iTerminal.app"
swift build --build-system native -c release
products="$(swift build --build-system native -c release --show-bin-path)"

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
ditto Assets/LinuxDistributions "$app/Contents/Resources/LinuxDistributions"
ditto Sources/iTerminal/Resources "$app/Contents/Resources"
cp "$products/iTerminal" "$app/Contents/MacOS/iTerminal"
if [ -d "$products/SwiftTerm_SwiftTerm.bundle" ]; then
    ditto "$products/SwiftTerm_SwiftTerm.bundle" "$app/Contents/Resources/SwiftTerm_SwiftTerm.bundle"
fi
cp -f .build/checkouts/SwiftTerm/LICENSE "$app/Contents/Resources/SwiftTerm-LICENSE.txt"
icon_temp="$(mktemp -d /tmp/iterminal-icon.XXXXXX)"
trap 'rm -rf "$icon_temp"' EXIT
mkdir -p "$icon_temp/AppIcon.iconset"
swift scripts/draw-app-icon.swift "$app/Contents/Resources/AppIcon.png"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$app/Contents/Resources/AppIcon.png" --out "$icon_temp/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" "$app/Contents/Resources/AppIcon.png" --out "$icon_temp/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icon_temp/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.iterminal.native</string>
    <key>CFBundleExecutable</key><string>iTerminal</string>
    <key>CFBundleName</key><string>iTerminal</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleIconFile</key><string>AppIcon.icns</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSDockTilePlugIn</key><string>iTerminalDockTilePlugIn.docktileplugin</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>iTerminal Host</string>
            <key>CFBundleTypeRole</key><string>Editor</string>
            <key>LSHandlerRank</key><string>Owner</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.iterminal.native.host</string>
            </array>
        </dict>
    </array>
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key><string>com.iterminal.native.host</string>
            <key>UTTypeDescription</key><string>iTerminal Host</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.json</string>
                <string>public.data</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>iterminalhost</string>
                </array>
            </dict>
        </dict>
    </array>
</dict>
</plist>
PLIST
dock_plugin="$app/Contents/PlugIns/iTerminalDockTilePlugIn.docktileplugin"
mkdir -p "$dock_plugin/Contents/MacOS"
cat > "$dock_plugin/Contents/Info.plist" <<PLUGIN_PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>iTerminalDockTilePlugIn</string>
    <key>CFBundleIdentifier</key><string>com.iterminal.native.docktileplugin</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>iTerminalDockTilePlugIn</string>
    <key>CFBundlePackageType</key><string>BNDL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSPrincipalClass</key><string>ITerminalDockTilePlugIn</string>
</dict>
</plist>
PLUGIN_PLIST
swiftc -O -parse-as-library -emit-library -Xlinker -bundle \
    -target "$(uname -m)-apple-macos13.0" \
    -module-name iTerminalDockTilePlugIn \
    -o "$dock_plugin/Contents/MacOS/iTerminalDockTilePlugIn" \
    Sources/DockTilePlugIn/DockTilePlugIn.swift
codesign --force --sign - "$dock_plugin"
codesign --force --sign - "$app"
printf '%s\n' "$app"
