#!/bin/zsh
# ─────────────────────────────────────────────────────────────────────────────
# Export MacToast.command — builds a ready-to-share MacToast.app
# Double-click it in Finder (or run it in Terminal). Needs Xcode installed.
#
# Output (in the "Export" folder next to this file):
#   MacToast.app                  – universal app (Apple Silicon + Intel), macOS 11+
#   MacToast-<version>.dmg        – drag-to-Applications installer, presets included
#   MacToast-<version>.zip        – the app zipped, for GitHub releases
#
# Signing: ad-hoc by default, so no Apple Developer account is needed.
# Have a "Developer ID Application" certificate? Run:
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./"Export MacToast.command"
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

ROOT="${0:A:h}"
PROJECT="$ROOT/MacToast/MacToast.xcodeproj"
BUILD="$ROOT/.build"
OUT="$ROOT/Export"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

cd "$ROOT"
echo "▶ MacToast export"

if ! xcode-select -p >/dev/null 2>&1 || ! xcodebuild -version >/dev/null 2>&1; then
  echo "✗ Xcode is not installed or not selected. Install Xcode, then run: sudo xcode-select -s /Applications/Xcode.app"
  read -k1 "?Press any key to close…"; exit 1
fi
xcodebuild -version | head -1

rm -rf "$BUILD" "$OUT"
mkdir -p "$OUT"

echo "▶ Building universal Release (arm64 + x86_64)…"
xcodebuild \
  -project "$PROJECT" \
  -target MacToast \
  -configuration Release \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="$SIGN_IDENTITY" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" \
  SYMROOT="$BUILD" OBJROOT="$BUILD/obj" \
  build > "$ROOT/build.log" 2>&1 && BUILD_OK=1 || BUILD_OK=0
grep -E "error:|BUILD (SUCCEEDED|FAILED)" "$ROOT/build.log" | sort -u || true

APP_BUILT="$BUILD/Release/MacToast.app"
if [[ $BUILD_OK -ne 1 || ! -x "$APP_BUILT/Contents/MacOS/MacToast" ]]; then
  echo "  Full log: $ROOT/build.log"
  echo "✗ Build failed. Open the project in Xcode to see the errors."
  [[ -t 0 ]] && read -k1 "?Press any key to close…"; exit 1
fi
rm -f "$ROOT/build.log"

ditto "$APP_BUILT" "$OUT/MacToast.app"
APP="$OUT/MacToast.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist" 2>/dev/null || echo "1.0.1")

echo "▶ Signing ($([[ "$SIGN_IDENTITY" == "-" ]] && echo ad-hoc || echo "$SIGN_IDENTITY"))…"
codesign --force --deep --options runtime --timestamp=none --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict "$APP" && echo "  signature OK"
echo "  architectures: $(lipo -archs "$APP/Contents/MacOS/MacToast")"

echo "▶ Making ZIP…"
ditto -c -k --keepParent "$APP" "$OUT/MacToast-$VERSION.zip"

echo "▶ Making DMG…"
STAGE="$BUILD/dmg"
rm -rf "$STAGE"; mkdir -p "$STAGE"
ditto "$APP" "$STAGE/MacToast.app"
ln -s /Applications "$STAGE/Applications"
[[ -d "$ROOT/Presets" ]] && ditto "$ROOT/Presets" "$STAGE/Error Presets"
cat > "$STAGE/READ ME FIRST.txt" <<'TXT'
MacToast — for the Crazy Error community

1. Drag MacToast into Applications.
2. Open it. If macOS blocks it: System Settings → Privacy & Security → Open Anyway.
3. Allow Screen Recording (screenshots) and Notifications when asked.
   On Big Sur – Sonoma, quit and reopen MacToast after allowing Screen Recording.
4. Copy the "Error Presets" folder to ~/Desktop/Scripts for the Terminal Runner tab
   (or click "Add example error presets" inside MacToast).
TXT
hdiutil create -volname "MacToast $VERSION" -srcfolder "$STAGE" -ov -format UDZO \
  "$OUT/MacToast-$VERSION.dmg" >/dev/null

rm -rf "$BUILD"
echo "✓ Done → $OUT"
open "$OUT"
