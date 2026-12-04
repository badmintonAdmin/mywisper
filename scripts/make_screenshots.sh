#!/bin/bash
# Render MyWhisper's screens (light + dark) to PNGs for App Store screenshots / marketing art.
# Builds a DEBUG copy of the App Store variant under a separate bundle ID, so it runs with
# clean default settings and never touches the real app's data, permissions or API key.
#   scripts/make_screenshots.sh [output_dir]     (default: appstore/screenshots/raw)
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OUT="${1:-$PROJECT_DIR/appstore/screenshots/raw}"
BUILD="$PROJECT_DIR/build/screenshots"
XCODE_PATH="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

DEVELOPER_DIR="$XCODE_PATH" xcodebuild -project "$PROJECT_DIR/MyWhisper.xcodeproj" -scheme MyWhisper \
    -configuration Debug ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG APPSTORE" \
    PRODUCT_BUNDLE_IDENTIFIER=com.barssoft.mywhisper.screenshots \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
    CONFIGURATION_BUILD_DIR="$BUILD" build -quiet
mkdir -p "$OUT"
# Launch through LaunchServices (not the bare binary) so macOS treats it as its own app, not
# as part of the terminal, for privacy checks.
open -W -n "$BUILD/MyWhisper.app" --args -MWScreenshots "$OUT"
ls -1 "$OUT"
