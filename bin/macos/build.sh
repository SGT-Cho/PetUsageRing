#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_ROOT=${CODEX_PET_PROJECT_ROOT:-${SCRIPT_DIR:h:h}}
SOURCE="$PROJECT_ROOT/src/CodexPetLimitRingsMac.swift"
OUTPUT="$PROJECT_ROOT/bin/CodexPetLimitRingsMac"
APP_DIR="$PROJECT_ROOT/bin/CodexPetLimitRingsMac.app"
APP_EXEC="$APP_DIR/Contents/MacOS/CodexPetLimitRingsMac"
APP_PLIST="$APP_DIR/Contents/Info.plist"
BUILD_CACHE="$PROJECT_ROOT/.build"

if [[ ! -f "$SOURCE" ]]; then
  echo "Missing Swift source: $SOURCE" >&2
  exit 1
fi

mkdir -p "$PROJECT_ROOT/bin" "$BUILD_CACHE/clang-module-cache" "$BUILD_CACHE/swift-module-cache"
export CLANG_MODULE_CACHE_PATH="$BUILD_CACHE/clang-module-cache"
export SWIFT_MODULE_CACHE_PATH="$BUILD_CACHE/swift-module-cache"
export MODULE_CACHE_DIR="$BUILD_CACHE/clang-module-cache"
swiftc -O "$SOURCE" -o "$OUTPUT"
chmod +x "$OUTPUT"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$OUTPUT" "$APP_EXEC"
chmod +x "$APP_EXEC"
cat > "$APP_PLIST" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>CodexPetLimitRingsMac</string>
  <key>CFBundleIdentifier</key>
  <string>local.codex-pet-limit-rings.mac</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Codex Pet Limit Rings</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST
echo "Built: $OUTPUT"
echo "App: $APP_DIR"
