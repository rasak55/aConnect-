#!/bin/bash
set -euo pipefail

APP_NAME="aConnect+"
EXEC_NAME="aConnectPlus"
BUNDLE_ID="com.aconnectplus.app"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Building release binary..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$ROOT_DIR/.build/release/$EXEC_NAME"
if [ ! -f "$BIN_PATH" ]; then
    echo "Error: Binary not found at $BIN_PATH"
    exit 1
fi

echo "==> Creating $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$FRAMEWORKS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$EXEC_NAME"
chmod +x "$MACOS_DIR/$EXEC_NAME"

# Copy app icon if present
ICON_SRC="$ROOT_DIR/assets/AppIcon.icns"
if [ -f "$ICON_SRC" ]; then
    cp "$ICON_SRC" "$RESOURCES_DIR/AppIcon.icns"
fi

# Embed libmtp and libusb dylibs so the .app is self-contained
LIBMTP_SRC="/opt/homebrew/opt/libmtp/lib/libmtp.9.dylib"
LIBUSB_SRC="/opt/homebrew/opt/libusb/lib/libusb-1.0.0.dylib"

if [ -f "$LIBMTP_SRC" ]; then
    cp -L "$LIBMTP_SRC" "$FRAMEWORKS_DIR/libmtp.9.dylib"
    chmod 755 "$FRAMEWORKS_DIR/libmtp.9.dylib"
fi

if [ -f "$LIBUSB_SRC" ]; then
    cp -L "$LIBUSB_SRC" "$FRAMEWORKS_DIR/libusb-1.0.0.dylib"
    chmod 755 "$FRAMEWORKS_DIR/libusb-1.0.0.dylib"
fi

echo "==> Fixing dylib install names & rpath..."
install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/$EXEC_NAME" 2>/dev/null || true

# Fix executable -> libmtp
ORIG_MTP_REF=$(otool -L "$MACOS_DIR/$EXEC_NAME" | awk '/libmtp/ {print $1; exit}')
if [ -n "${ORIG_MTP_REF:-}" ]; then
    install_name_tool -change "$ORIG_MTP_REF" "@rpath/libmtp.9.dylib" "$MACOS_DIR/$EXEC_NAME"
fi

# Fix libmtp id and libmtp -> libusb
if [ -f "$FRAMEWORKS_DIR/libmtp.9.dylib" ]; then
    install_name_tool -id "@rpath/libmtp.9.dylib" "$FRAMEWORKS_DIR/libmtp.9.dylib"
    ORIG_USB_REF=$(otool -L "$FRAMEWORKS_DIR/libmtp.9.dylib" | awk '/libusb/ {print $1; exit}')
    if [ -n "${ORIG_USB_REF:-}" ]; then
        install_name_tool -change "$ORIG_USB_REF" "@rpath/libusb-1.0.0.dylib" "$FRAMEWORKS_DIR/libmtp.9.dylib"
    fi
fi

if [ -f "$FRAMEWORKS_DIR/libusb-1.0.0.dylib" ]; then
    install_name_tool -id "@rpath/libusb-1.0.0.dylib" "$FRAMEWORKS_DIR/libusb-1.0.0.dylib"
fi

# Create Info.plist
cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>th</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${EXEC_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo "==> Ad-hoc code signing bundle..."
codesign --force --sign - "$FRAMEWORKS_DIR/libusb-1.0.0.dylib" 2>/dev/null || true
codesign --force --sign - "$FRAMEWORKS_DIR/libmtp.9.dylib" 2>/dev/null || true
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Refreshing LaunchServices icon registration..."
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_BUNDLE" 2>/dev/null || true
touch "$APP_BUNDLE"

echo "==> Done! App bundle created at: $APP_BUNDLE"
