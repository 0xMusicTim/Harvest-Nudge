#!/bin/bash
# Builds "Harvest Nudge.app" (Apple Silicon + Intel) and zips it as build/HarvestNudge-mac.zip.
# Runs on a Mac with Xcode or the Command Line Tools (GitHub Actions does this for every upload).
#   bash mac/build.sh 3.4.0 57      → version 3.4.0, build number 57
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${1:-0.0.0}"
BUILD="${2:-1}"
OUT=build
APP="$OUT/Harvest Nudge.app"

echo "== Harvest Nudge for Mac $VERSION ($BUILD)"
swiftc --version
rm -rf "$OUT"
mkdir -p "$OUT"

for arch in arm64 x86_64; do
    echo "== compiling $arch"
    if ! swiftc -O -swift-version 5 -module-name HarvestNudge \
        -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$arch-apple-macos13.0" \
        -o "$OUT/HarvestNudge-$arch" Sources/*.swift 2>&1 | tee "$OUT/swiftc-$arch.log"; then
        # repeat the errors as GitHub annotations, so they show on the run's summary page
        grep -E "^Sources/[^:]+:[0-9]+:[0-9]+: error: " "$OUT/swiftc-$arch.log" | head -20 |
            sed -E 's#^(Sources/[^:]+):([0-9]+):([0-9]+): error: (.*)$#::error file=mac/\1,line=\2,col=\3::\4#' || true
        exit 1
    fi
done
lipo -create -output "$OUT/HarvestNudge" "$OUT/HarvestNudge-arm64" "$OUT/HarvestNudge-x86_64"
lipo -info "$OUT/HarvestNudge"

echo "== bundling"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$OUT/HarvestNudge" "$APP/Contents/MacOS/HarvestNudge"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Ad-hoc signature: required to run on Apple Silicon. It isn't an Apple Developer ID, so the first launch
# needs System Settings → Privacy & Security → Open Anyway.
codesign --force --deep --sign - "$APP"
codesign --verify --verbose=2 "$APP"

echo "== zipping"
(cd "$OUT" && ditto -c -k --sequesterRsrc --keepParent "Harvest Nudge.app" HarvestNudge-mac.zip)
ls -l "$OUT/HarvestNudge-mac.zip"

echo -n "bundle version: "
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist"
echo "== done"
