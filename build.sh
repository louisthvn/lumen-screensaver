#!/bin/bash
# Builds Lumen.saver, Lumen.app and the lumen-render tool into ./build
#   ./build.sh            build everything
#   ./build.sh install    build, then install the saver for the current user
#   ./build.sh run        build, then open the preview app
#   ./build.sh tool       build only the lumen-render tool
set -euo pipefail
cd "$(dirname "$0")"

NAME=Lumen
BUNDLE_ID=com.lumen.screensaver
VERSION=1.1
BUILD=build
ARCH=$(uname -m)
FLAGS=(-swift-version 5 -O -target "$ARCH-apple-macos26.0" -module-name "$NAME")

SHARED=()
while IFS= read -r f; do SHARED+=("$f"); done < <(find Sources/Core Sources/UI -name '*.swift' | sort)
mkdir -p "$BUILD"

build_tool() {
  echo "▸ lumen-render"
  swiftc "${FLAGS[@]}" Sources/Core/SceneLibrary.swift Tools/render/main.swift -o "$BUILD/lumen-render"
  echo "▸ thumbnails"
  rm -rf "$BUILD/Thumbs"
  "$BUILD/lumen-render" all --out "$BUILD/Thumbs" --size 480x300 --time 30 > /dev/null
}

plist() { # path, executable, bundle id, package type, extra
  cat > "$1" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>$2</string>
  <key>CFBundleIdentifier</key><string>$3</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>$4</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
$5
</dict>
</plist>
EOF
}

build_saver() {
  echo "▸ $NAME.saver"
  local S="$BUILD/$NAME.saver/Contents"
  rm -rf "$BUILD/$NAME.saver"
  mkdir -p "$S/MacOS" "$S/Resources"
  swiftc "${FLAGS[@]}" -parse-as-library -emit-library \
    "${SHARED[@]}" Sources/Saver/*.swift \
    -framework ScreenSaver -o "$S/MacOS/$NAME"
  cp -R Resources/Scenes "$S/Resources/Scenes"
  cp -R "$BUILD/Thumbs" "$S/Resources/Thumbs"
  [ -f Resources/thumbnail.png ] && cp Resources/thumbnail*.png "$S/Resources/" || true
  plist "$S/Info.plist" "$NAME" "$BUNDLE_ID" BNDL "  <key>NSPrincipalClass</key><string>LumenSaverView</string>"
  codesign --force --sign - "$BUILD/$NAME.saver" 2>/dev/null
}

build_app() {
  echo "▸ $NAME.app"
  local A="$BUILD/$NAME.app/Contents"
  rm -rf "$BUILD/$NAME.app"
  mkdir -p "$A/MacOS" "$A/Resources"
  swiftc "${FLAGS[@]}" "${SHARED[@]}" Sources/App/*.swift -o "$A/MacOS/$NAME"
  cp -R Resources/Scenes "$A/Resources/Scenes"
  cp -R "$BUILD/Thumbs" "$A/Resources/Thumbs"
  cp -R "$BUILD/$NAME.saver" "$A/Resources/$NAME.saver"
  local extra="  <key>NSPrincipalClass</key><string>NSApplication</string>"
  if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$A/Resources/"
    extra="$extra
  <key>CFBundleIconFile</key><string>AppIcon</string>"
  fi
  plist "$A/Info.plist" "$NAME" "$BUNDLE_ID.app" APPL "$extra"
  codesign --force --deep --sign - "$BUILD/$NAME.app" 2>/dev/null
}

case "${1:-all}" in
  tool) build_tool ;;
  all|install|run)
    build_tool
    build_saver
    build_app
    echo "✓ built $BUILD/$NAME.saver and $BUILD/$NAME.app"
    if [ "${1:-}" = install ]; then
      mkdir -p "$HOME/Library/Screen Savers"
      rm -rf "$HOME/Library/Screen Savers/$NAME.saver"
      cp -R "$BUILD/$NAME.saver" "$HOME/Library/Screen Savers/"
      echo "✓ installed to ~/Library/Screen Savers — pick “$NAME” in System Settings › Screen Saver"
    fi
    if [ "${1:-}" = run ]; then open "$BUILD/$NAME.app"; fi
    ;;
  *) echo "usage: ./build.sh [all|install|run|tool]"; exit 1 ;;
esac
