#!/bin/bash
# Builds RamBar, wraps it into a proper .app bundle (LSUIElement → no Dock icon),
# ad-hoc signs it, and optionally launches it.
#
# Usage:
#   ./build.sh          compile + bundle for this Mac's arch, ad-hoc sign
#   ./build.sh --run    ...and launch it (kills any previous instance)
#   ./build.sh --dist   universal (arm64 + x86_64) build → distributable zip
set -euo pipefail
cd "$(dirname "$0")"

VERSION=1.2
APP="build/RamBar.app"

# Renders RamBar.icns from the code-drawn source art (Tools/make-icon.swift),
# skipping if already built. Requires icon-source.png in the repo root.
ensure_icon() {
    [[ -f RamBar.icns ]] && return 0
    [[ -f icon-source.png ]] || { echo "  (no icon-source.png — using generic icon)"; return 0; }
    echo "▸ Rendering app icon…"
    local tmpd set
    tmpd="$(mktemp -d)"; set="$tmpd/RamBar.iconset"; mkdir -p "$set"
    sips -z 16   16   icon-source.png --out "$set/icon_16x16.png"      >/dev/null
    sips -z 32   32   icon-source.png --out "$set/icon_16x16@2x.png"    >/dev/null
    sips -z 32   32   icon-source.png --out "$set/icon_32x32.png"       >/dev/null
    sips -z 64   64   icon-source.png --out "$set/icon_32x32@2x.png"    >/dev/null
    sips -z 128  128  icon-source.png --out "$set/icon_128x128.png"     >/dev/null
    sips -z 256  256  icon-source.png --out "$set/icon_128x128@2x.png"  >/dev/null
    sips -z 256  256  icon-source.png --out "$set/icon_256x256.png"     >/dev/null
    sips -z 512  512  icon-source.png --out "$set/icon_256x256@2x.png"  >/dev/null
    sips -z 512  512  icon-source.png --out "$set/icon_512x512.png"     >/dev/null
    sips -z 1024 1024 icon-source.png --out "$set/icon_512x512@2x.png"  >/dev/null
    iconutil -c icns -o RamBar.icns "$set"
    rm -rf "$tmpd"
}

make_bundle() { # $1 = path to binary to place in the bundle
    echo "▸ Assembling bundle…"
    rm -rf "$APP"
    mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
    cp "$1" "$APP/Contents/MacOS/RamBar"
    ensure_icon
    if [[ -f RamBar.icns ]]; then
        cp RamBar.icns "$APP/Contents/Resources/AppIcon.icns"
    fi

    cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>RamBar</string>
    <key>CFBundleDisplayName</key><string>RamBar</string>
    <key>CFBundleIdentifier</key><string>local.eg.rambar</string>
    <key>CFBundleExecutable</key><string>RamBar</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>LSUIElement</key><true/>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

    echo "▸ Ad-hoc signing…"
    # Fail loudly: a silently-unsigned bundle would ship and get rejected by
    # Gatekeeper (or worse, run unverified) — never archive one.
    codesign --force --sign - "$APP" || { echo "error: codesign failed"; exit 1; }
    codesign --verify --strict "$APP" || { echo "error: signature verification failed"; exit 1; }
}

# Resolve SwiftPM's binary directory for a build configuration. Never hardcode
# the layout (.build/release, .build/out/Products, …): it varies by backend and
# SwiftPM version — ask the tool. (stderr silenced + last line, so build chatter
# can never pollute the resolved path.)
bin_path() { swift build --show-bin-path "$@" 2>/dev/null | tail -1; }

if [[ "${1:-}" == "--dist" ]]; then
    # Separate scratch paths: each --arch build writes its own product tree,
    # so without them the second arch would overwrite the first. Binary dirs
    # are resolved with --show-bin-path rather than assumed.
    echo "▸ Compiling arm64…"
    swift build -c release --arch arm64 --scratch-path .build/dist-arm64
    echo "▸ Compiling x86_64…"
    swift build -c release --arch x86_64 --scratch-path .build/dist-x86_64
    ARM_BIN="$(bin_path -c release --arch arm64 --scratch-path .build/dist-arm64)/RamBar"
    X86_BIN="$(bin_path -c release --arch x86_64 --scratch-path .build/dist-x86_64)/RamBar"
    [[ -f "$ARM_BIN" ]] || { echo "error: arm64 binary not found at $ARM_BIN"; exit 1; }
    [[ -f "$X86_BIN" ]] || { echo "error: x86_64 binary not found at $X86_BIN"; exit 1; }
    echo "▸ Creating universal binary…"
    mkdir -p build
    lipo -create "$ARM_BIN" "$X86_BIN" -output build/RamBar-universal
    # Prove both arches actually made it into the fat file.
    ARCHS="$(lipo -archs build/RamBar-universal)"
    [[ "$ARCHS" == *arm64* && "$ARCHS" == *x86_64* ]] \
        || { echo "error: universal binary missing architectures: $ARCHS"; exit 1; }
    make_bundle build/RamBar-universal
    ZIP="build/RamBar-${VERSION}-universal.zip"
    ditto -c -k --keepParent "$APP" "$ZIP"
    echo "▸ Done: $ZIP ($(du -h "$ZIP" | cut -f1 | tr -d ' '))"

    # Also produce a drag-install .dmg: open it, drag RamBar to Applications.
    echo "▸ Building installer disk image…"
    DMG="build/RamBar-${VERSION}-universal.dmg"
    STAGE="$(mktemp -d)"
    cp -R "$APP" "$STAGE/RamBar.app"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "RamBar" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
    rm -rf "$STAGE"
    echo "▸ Done: $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
    exit 0
fi

echo "▸ Compiling (release)…"
swift build -c release
make_bundle "$(bin_path -c release)/RamBar"

echo "▸ Done: $APP"
if [[ "${1:-}" == "--run" ]]; then
    # Kill any previous instance, then launch fresh.
    pkill -x RamBar 2>/dev/null || true
    sleep 0.5
    open "$APP"
    echo "▸ Launched RamBar — look at your menu bar ✨"
fi