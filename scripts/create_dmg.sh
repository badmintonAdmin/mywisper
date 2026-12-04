#!/bin/bash
# Create a styled DMG installer for MyWhisper
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
APP_NAME="MyWhisper"
DMG_NAME="MyWhisper.dmg"
VOLUME_NAME="MyWhisper"
STAGING_DIR="$PROJECT_DIR/build/dmg_staging"
# Full Xcode is required (Metal compilation + xcodebuild). Override with DEVELOPER_DIR.
XCODE_PATH="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
ARCH="${ARCH:-arm64}"            # target arch for both the app and whisper.cpp
# Signing identity. Prefer a real certificate over ad-hoc: TCC (Accessibility) ties its grant
# to the signing identity, and ad-hoc identity changes every build — which is why the permission
# died after every reinstall.
#   1. "Developer ID Application" — for distribution: hardened runtime + notarization, so
#      Gatekeeper opens the app with no "damaged / unidentified developer" warning.
#   2. "Apple Development" — local builds only (Gatekeeper still blocks it on other Macs).
#   3. ad-hoc ("-") — last resort.
CODESIGN_ID="${CODESIGN_ID:-}"
if [ -z "$CODESIGN_ID" ]; then
    IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null)"
    if echo "$IDENTITIES" | grep -q "Developer ID Application"; then
        CODESIGN_ID="Developer ID Application"
    elif echo "$IDENTITIES" | grep -q "Apple Development"; then
        CODESIGN_ID="Apple Development"
    else
        CODESIGN_ID="-"
    fi
fi
echo "  Codesign identity: $CODESIGN_ID"
ENTITLEMENTS="$PROJECT_DIR/MyWhisper/MyWhisper.entitlements"
case "$CODESIGN_ID" in
    "Developer ID"*) SIGN_FLAGS=(--options runtime --timestamp); IS_DEVELOPER_ID=1 ;;
    *)               SIGN_FLAGS=(--timestamp=none);              IS_DEVELOPER_ID=0 ;;
esac
# Notarization (Developer ID only). Credentials live in the keychain, stored once with:
#   xcrun notarytool store-credentials notary --apple-id <apple id> --team-id 7KH9QVNN54
# NOTARIZE=0 skips it (e.g. a quick local test build).
NOTARY_PROFILE="${NOTARY_PROFILE:-notary}"
NOTARIZE="${NOTARIZE:-$IS_DEVELOPER_ID}"

# Submit a file to Apple's notary service, wait for the verdict, staple the ticket.
notarize() {
    local target="$1" submit="$1"
    if [ "${target##*.}" = "app" ]; then
        submit="$PROJECT_DIR/build/notarize_$APP_NAME.zip"
        rm -f "$submit"
        ditto -c -k --keepParent "$target" "$submit"
    fi
    echo "  Notarizing $(basename "$target") (usually 1-5 min)..."
    local out
    out="$(xcrun notarytool submit "$submit" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1)" || true
    echo "$out" | grep -E '^\s*(id|status):' | sed 's/^/    /'
    if ! echo "$out" | grep -q 'status: Accepted'; then
        local sid
        sid="$(echo "$out" | awk '/^ *id:/{print $2; exit}')"
        echo "ERROR: notarization failed for $(basename "$target")"
        [ -n "$sid" ] && xcrun notarytool log "$sid" --keychain-profile "$NOTARY_PROFILE" || echo "$out"
        exit 1
    fi
    [ "$submit" != "$target" ] && rm -f "$submit"
    xcrun stapler staple -q "$target"
    xcrun stapler validate -q "$target" && echo "  Stapled: $(basename "$target")"
}
BG_DIR="$PROJECT_DIR/build/dmg_background"

# Output goes to a per-arch folder: arm64 → installation/Silicon, x86_64 → installation/Intel.
if [ "$ARCH" = "x86_64" ]; then
    OUT_SUBDIR="Intel"
else
    OUT_SUBDIR="Silicon"
fi
DMG_OUTPUT="$PROJECT_DIR/installation/$OUT_SUBDIR/$DMG_NAME"

echo "=== Building MyWhisper DMG ($ARCH) ==="

# 1. Build Release
echo "[1/6] Building Release ($ARCH)..."
# Remove the previous build first: macOS (App Management) refuses to let xcodebuild modify a
# notarized Developer ID app in place ("Operation not permitted"), but deleting it is allowed.
rm -rf "$PROJECT_DIR/build/Release/$APP_NAME.app"
DEVELOPER_DIR="$XCODE_PATH" xcodebuild \
    -project "$PROJECT_DIR/MyWhisper.xcodeproj" \
    -scheme MyWhisper \
    -configuration Release \
    ARCHS="$ARCH" \
    ONLY_ACTIVE_ARCH=NO \
    build \
    CONFIGURATION_BUILD_DIR="$PROJECT_DIR/build/Release" \
    -quiet

APP_PATH="$PROJECT_DIR/build/Release/$APP_NAME.app"
if [ ! -d "$APP_PATH" ]; then
    echo "ERROR: Build failed — $APP_PATH not found"
    exit 1
fi
echo "  Built: $APP_PATH"

# Build whisper.cpp natively if needed, then bundle whisper-cli + ALL its dylibs into the
# app so the binary is fully self-contained (no dependency on ~/Downloads/whisper.cpp).
echo "  Ensuring native whisper.cpp build..."
WHISPER_BUILD="$(DEVELOPER_DIR="$XCODE_PATH" ARCH="$ARCH" bash "$SCRIPT_DIR/build_whisper.sh" | tail -1)"
bash "$SCRIPT_DIR/bundle_whisper.sh" "$APP_PATH/Contents/Resources" "$WHISPER_BUILD" "$CODESIGN_ID" "$ARCH"

# Re-sign the app: we modified Resources after Xcode signed it. Nested code (whisper-cli +
# dylibs) is already signed by bundle_whisper.sh, so sign only the outer bundle — inside-out,
# no --deep — with our entitlements (microphone under the hardened runtime). Passing them
# explicitly also drops the get-task-allow that Xcode's development signing adds, which
# notarization rejects.
echo "  Re-signing app bundle..."
codesign --force "${SIGN_FLAGS[@]}" --entitlements "$ENTITLEMENTS" -s "$CODESIGN_ID" "$APP_PATH"
codesign --verify --deep --strict "$APP_PATH"

if [ "$NOTARIZE" = "1" ]; then
    notarize "$APP_PATH"
fi

# 2. Create DMG background image
echo "[2/6] Creating DMG background..."
mkdir -p "$BG_DIR"
swift "$SCRIPT_DIR/make_dmg_background.swift" "$BG_DIR/background.png"

# 3. Prepare staging directory
echo "[3/6] Staging..."
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR"
ditto "$APP_PATH" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

# Copy background if it exists
if [ -f "$BG_DIR/background.png" ]; then
    mkdir -p "$STAGING_DIR/.background"
    cp "$BG_DIR/background.png" "$STAGING_DIR/.background/background.png"
fi

# 4. Detach any existing mount and remove old DMG
echo "[4/6] Cleaning up old DMG..."
mkdir -p "$(dirname "$DMG_OUTPUT")"
hdiutil detach "/Volumes/$VOLUME_NAME" -quiet 2>/dev/null || true
sleep 1
rm -f "$DMG_OUTPUT"
rm -f "$PROJECT_DIR/build/temp_$DMG_NAME"

# 5. Create DMG
echo "[5/6] Creating DMG..."

# Create a writable DMG first
hdiutil create \
    -volname "$VOLUME_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDRW \
    "$PROJECT_DIR/build/temp_$DMG_NAME" \
    -quiet

# Mount it to apply styling
MOUNT_OUTPUT=$(hdiutil attach "$PROJECT_DIR/build/temp_$DMG_NAME" -readwrite -noverify -noautoopen)
MOUNT_POINT=$(echo "$MOUNT_OUTPUT" | grep "/Volumes/" | sed 's/.*\/Volumes/\/Volumes/')
sleep 1

# Style the DMG window with AppleScript
if [ -f "$STAGING_DIR/.background/background.png" ]; then
    osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLUME_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {200, 200, 720, 540}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 72
        set background picture of theViewOptions to file ".background:background.png"
        set position of item "$APP_NAME.app" of container window to {130, 170}
        set position of item "Applications" of container window to {390, 170}
        close
        open
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT
else
    # Plain styling without background
    osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLUME_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {100, 100, 660, 450}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 96
        set position of item "$APP_NAME.app" of container window to {140, 170}
        set position of item "Applications" of container window to {420, 170}
        close
        open
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT
fi

# Detach
hdiutil detach "$MOUNT_POINT" -quiet
sleep 1

# Convert to compressed read-only DMG
hdiutil convert \
    "$PROJECT_DIR/build/temp_$DMG_NAME" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -o "$DMG_OUTPUT" \
    -quiet

rm -f "$PROJECT_DIR/build/temp_$DMG_NAME"

# Sign + notarize the DMG itself, so Gatekeeper trusts the download even offline.
if [ "$IS_DEVELOPER_ID" = "1" ]; then
    codesign --force --timestamp -s "$CODESIGN_ID" "$DMG_OUTPUT"
fi
if [ "$NOTARIZE" = "1" ]; then
    notarize "$DMG_OUTPUT"
    spctl -a -t open --context context:primary-signature -v "$DMG_OUTPUT" 2>&1 | sed 's/^/  /'
    spctl -a -t exec -v "$APP_PATH" 2>&1 | sed 's/^/  /'
fi

# 6. Done
echo "[6/6] Done!"
DMG_SIZE=$(du -h "$DMG_OUTPUT" | awk '{print $1}')
echo ""
echo "  DMG: $DMG_OUTPUT ($DMG_SIZE)"
echo ""
echo "  To install:"
echo "    1. Open $DMG_OUTPUT"
echo "    2. Drag MyWhisper to Applications"
echo "    3. Grant Microphone + Accessibility on first launch"
echo ""
