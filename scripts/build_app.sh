#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="DashuCursor"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
ICON_TMP="$DIST_DIR/.icon_build"

echo "==> Building Release arm64 binary..."
cd "$ROOT_DIR"
swift build -c release --arch arm64

BIN_PATH="$(swift build -c release --arch arm64 --show-bin-path)/${APP_NAME}"
if [[ ! -x "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE" "$ICON_TMP"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$ICON_TMP/AppIcon.iconset"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
chmod +x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"

echo "==> Generating Retina AppIcon.icns..."
"$BIN_PATH" --export-icon "$ICON_TMP/icon_1024.png"

for sz in 16 32 128 256 512; do
    sips -z "$sz" "$sz" "$ICON_TMP/icon_1024.png" --out "$ICON_TMP/AppIcon.iconset/icon_${sz}x${sz}.png" >/dev/null
    sz2=$((sz * 2))
    sips -z "$sz2" "$sz2" "$ICON_TMP/icon_1024.png" --out "$ICON_TMP/AppIcon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICON_TMP/AppIcon.iconset" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

cat > "$APP_BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>大鼠指针</string>
    <key>CFBundleExecutable</key>
    <string>DashuCursor</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.dashucursor.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>DashuCursor</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.entertainment</string>
    <key>LSArchitecturePriority</key>
    <array>
        <string>arm64</string>
    </array>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
PLIST

echo "==> Ad-hoc code signing for Apple Silicon..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Creating distributable ZIP archive..."
rm -f "$DIST_DIR/${APP_NAME}-arm64.zip" "$DIST_DIR/${APP_NAME}-arm64.dmg"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$DIST_DIR/${APP_NAME}-arm64.zip"

echo "==> Creating DMG installer..."
DMG_STAGING="$ICON_TMP/dmg_staging"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "DashuCursor" -srcfolder "$DMG_STAGING" -ov -format UDZO "$DIST_DIR/${APP_NAME}-arm64.dmg" >/dev/null

rm -rf "$ICON_TMP"

echo "==> Build complete!"
ls -lh "$DIST_DIR"
file "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
