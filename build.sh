#!/bin/bash
# Builds MacZones.app and a disk image to install it, without Xcode or an Apple Developer account.
#
#   ./build.sh            release build -> build/MacZones.app and build/MacZones.dmg
#   ./build.sh debug      debug build (no disk image)
#
# The app is ad-hoc signed unless you pass a signing identity:
#
#   SIGN_IDENTITY="Developer ID Application: ..." ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP="build/MacZones.app"
EXTRA_FLAGS=()
if [ -n "${SWIFT_BUILD_FLAGS:-}" ]; then
    read -r -a EXTRA_FLAGS <<< "$SWIFT_BUILD_FLAGS"
fi

# Build universal binary (Apple silicon + Intel) unless ARCHS is overridden.
ARCH_LIST=(${ARCHS:-arm64 x86_64})
WORK_TMP="$(mktemp -d)"
trap 'rm -rf "$WORK_TMP"' EXIT
BINARIES=()
for ARCH in "${ARCH_LIST[@]}"; do
    swift build -c "$CONFIG" --triple "$ARCH-apple-macosx14.0" ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"}
    BIN_SRC="$(swift build -c "$CONFIG" --triple "$ARCH-apple-macosx14.0" ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --show-bin-path)/MacZones"
    BIN_DST="$WORK_TMP/MacZones-$ARCH"
    cp "$BIN_SRC" "$BIN_DST"
    BINARIES+=("$BIN_DST")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [ "${#BINARIES[@]}" -gt 1 ]; then
    lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/MacZones"
else
    cp "${BINARIES[0]}" "$APP/Contents/MacOS/MacZones"
fi
chmod +x "$APP/Contents/MacOS/MacZones"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP (signed with: ${SIGN_IDENTITY:-ad-hoc})"

if [ "$CONFIG" = "release" ]; then
    STAGE="$WORK_TMP/dmg"
    mkdir -p "$STAGE"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"
    rm -f build/MacZones.dmg
    hdiutil create -volname "MacZones" -srcfolder "$STAGE" -fs HFS+ -format UDZO -quiet build/MacZones.dmg
    echo "Built build/MacZones.dmg"
fi
echo "Run it with: open $APP"
