#!/bin/bash
# Build the Mac App Store version of MyWhisper as a signed .pkg for App Store Connect.
#
# Differences from the website DMG (scripts/create_dmg.sh):
#   - compiled with the APPSTORE flag: no auto-paste (text is copied, user presses ⌘V), sandbox-safe
#     hotkeys, bundled whisper-cli only, no legacy "mywisper" migration;
#   - App Sandbox entitlements (MyWhisper/MyWhisper-AppStore.entitlements);
#   - Apple Silicon only (arm64, Metal) — the App Store version is not offered for Intel Macs;
#   - signed with "Apple Distribution" + the Mac App Store provisioning profile, packaged with
#     "3rd Party Mac Developer Installer" / "Mac Installer Distribution" into a .pkg.
#
# Usage:
#   scripts/build_appstore.sh                 build + sign + package  → build/appstore/MyWhisper.pkg
#   UPLOAD=1 scripts/build_appstore.sh        …and upload it to App Store Connect (altool)
#   SIGN=0 scripts/build_appstore.sh          unsigned build only (checks the bundle)
#
# Needs (once): the two certificates above in the keychain, and the profile at
#   appstore/MyWhisper_Mac_App_Store.provisionprofile (Developer site → Profiles → Mac App Store
#   Connect → App ID com.barssoft.mywhisper). For UPLOAD=1, an app-specific password stored with:
#   xcrun altool --store-password-in-keychain-item MyWhisperUpload -u <apple id> -p <password>
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
XCODE_PATH="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
TEAM_ID="7KH9QVNN54"
BUNDLE_ID="com.barssoft.mywhisper"
APP_NAME="MyWhisper"
OUT="$PROJECT_DIR/build/appstore"
APP="$OUT/$APP_NAME.app"
PKG="$OUT/$APP_NAME.pkg"
PROFILE="${PROFILE:-$PROJECT_DIR/appstore/MyWhisper_Mac_App_Store.provisionprofile}"
SIGN="${SIGN:-1}"
UPLOAD="${UPLOAD:-0}"
APPLE_ID="${APPLE_ID:-}"   # your Apple ID e-mail, needed only for UPLOAD=1
APP_ENTITLEMENTS="$PROJECT_DIR/MyWhisper/MyWhisper-AppStore.entitlements"
CLI_ENTITLEMENTS="$PROJECT_DIR/MyWhisper/WhisperCLI-AppStore.entitlements"

identity() {  # first identity whose name matches any of the given patterns
    local ids; ids="$(security find-identity -v -p "$1" 2>/dev/null)"; shift
    for pat in "$@"; do
        local hit; hit="$(echo "$ids" | grep -o "\"$pat[^\"]*\"" | head -1 | tr -d '"')"
        [ -n "$hit" ] && { echo "$hit"; return; }
    done
}

if [ "$SIGN" = "1" ]; then
    APP_ID_SIGN="$(identity codesigning "Apple Distribution" "3rd Party Mac Developer Application")"
    PKG_ID_SIGN="$(identity basic "3rd Party Mac Developer Installer" "Mac Installer Distribution")"
    [ -n "$APP_ID_SIGN" ] || { echo "ERROR: no 'Apple Distribution' certificate in the keychain"; exit 1; }
    [ -n "$PKG_ID_SIGN" ] || { echo "ERROR: no 'Mac Installer Distribution' certificate in the keychain"; exit 1; }
    [ -f "$PROFILE" ] || { echo "ERROR: provisioning profile not found: $PROFILE"; exit 1; }
    echo "  App signing:  $APP_ID_SIGN"
    echo "  Pkg signing:  $PKG_ID_SIGN"
fi

echo "=== MyWhisper for the Mac App Store ==="
rm -rf "$OUT"; mkdir -p "$OUT"

# 1. App binary (arm64) with the APPSTORE flag (signing happens below, by hand).
echo "[1/5] Building app (arm64, APPSTORE)..."
DEVELOPER_DIR="$XCODE_PATH" xcodebuild \
    -project "$PROJECT_DIR/MyWhisper.xcodeproj" -scheme MyWhisper -configuration Release \
    ARCHS="arm64" ONLY_ACTIVE_ARCH=NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS="APPSTORE" \
    CODE_SIGN_ENTITLEMENTS="MyWhisper/MyWhisper-AppStore.entitlements" \
    CODE_SIGNING_ALLOWED=NO \
    CONFIGURATION_BUILD_DIR="$OUT/products" \
    build -quiet
ditto "$OUT/products/$APP_NAME.app" "$APP"
lipo -archs "$APP/Contents/MacOS/$APP_NAME"

# 2. whisper-cli + dylibs (arm64, Metal), self-contained via @loader_path.
echo "[2/5] Bundling whisper-cli (arm64)..."
RES="$APP/Contents/Resources"
WHISPER_BUILD="$(DEVELOPER_DIR="$XCODE_PATH" ARCH=arm64 bash "$SCRIPT_DIR/build_whisper.sh" | tail -1)"
bash "$SCRIPT_DIR/bundle_whisper.sh" "$RES" "$WHISPER_BUILD" "-" arm64 >/dev/null
for f in "$RES"/whisper-cli "$RES"/lib*.dylib; do echo "    $(basename "$f"): $(lipo -archs "$f")"; done

# 3. App Store–only resources and Info.plist keys.
echo "[3/5] App Store resources..."
cp "$PROJECT_DIR/appstore/container-migration.plist" "$RES/"
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :LSApplicationCategoryType string public.app-category.productivity" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :LSApplicationCategoryType public.app-category.productivity" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :ITSAppUsesNonExemptEncryption bool false" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :ITSAppUsesNonExemptEncryption false" "$PLIST"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
# App Store Connect needs a NEW build number for every upload — even one that failed
# processing. Default: "<project build>.<yymmddHHMM>", always increasing. Override: BUILD_NUMBER=…
PROJECT_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
BUILD_NO="${BUILD_NUMBER:-$PROJECT_BUILD.$(date +%y%m%d%H%M)}"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NO" "$PLIST"
echo "    version $VERSION ($BUILD_NO)"

if [ "$SIGN" != "1" ]; then
    echo "[4/5] SIGN=0 — skipping signing and packaging. Unsigned app: $APP"
    exit 0
fi

# 4. Sign inside-out: dylibs, whisper-cli (sandbox + inherit), then the app with the profile.
echo "[4/5] Signing..."
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
# A profile downloaded in Safari carries com.apple.quarantine; App Store Connect rejects any
# file with it (error 91109). Strip all extended attributes from the bundle before signing.
xattr -cr "$APP"
ENT="$OUT/app.entitlements"
cp "$APP_ENTITLEMENTS" "$ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $TEAM_ID.$BUNDLE_ID" "$ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $TEAM_ID" "$ENT"
for f in "$RES"/lib*.dylib; do
    codesign --force --timestamp -s "$APP_ID_SIGN" "$f"
done
codesign --force --timestamp --options runtime --entitlements "$CLI_ENTITLEMENTS" -s "$APP_ID_SIGN" "$RES/whisper-cli"
codesign --force --timestamp --options runtime --entitlements "$ENT" -s "$APP_ID_SIGN" "$APP"
codesign --verify --deep --strict "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -E 'app-sandbox|application-identifier' | sed 's/^/    /'

# 5. Installer package for App Store Connect.
echo "[5/5] Packaging..."
productbuild --component "$APP" /Applications --sign "$PKG_ID_SIGN" "$PKG"
pkgutil --check-signature "$PKG" | head -3 | sed 's/^/    /'
echo "  PKG: $PKG ($(du -h "$PKG" | awk '{print $1}'))"

if [ "$UPLOAD" = "1" ]; then
    [ -n "$APPLE_ID" ] || { echo "ERROR: set APPLE_ID=<your Apple ID e-mail> for UPLOAD=1"; exit 1; }
    echo "  Validating + uploading to App Store Connect..."
    xcrun altool --validate-app -f "$PKG" -t macos -u "$APPLE_ID" -p "@keychain:MyWhisperUpload"
    xcrun altool --upload-app -f "$PKG" -t macos -u "$APPLE_ID" -p "@keychain:MyWhisperUpload"
else
    echo "  Upload: UPLOAD=1 $0   (or drag the .pkg into Apple's Transporter app)"
fi
