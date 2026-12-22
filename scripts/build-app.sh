#!/bin/sh
# Builds dist/Perch.app for both chips. "--quick" builds only for the Mac you are on.
# PERCH_SIGN is the name of a signing certificate. Without one, macOS sees a new app after every
# update and asks again for things you already allowed. See scripts/make-certificate.sh.
set -eu
cd "$(dirname "$0")/.."

version="${PERCH_VERSION:-0.1.0}"
if [ "${1:-}" = "--quick" ]; then set --; else set -- --arch arm64 --arch x86_64; fi
swift build -c release "$@"
built="$(swift build -c release "$@" --show-bin-path)"

app="dist/Perch.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$built/Perch" "$built/perch-notify" "$app/Contents/MacOS/"
cp Assets/Perch.icns "$app/Contents/Resources/"
cp -R Birds "$app/Contents/Resources/"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.saifahmeddd.perch</string>
  <key>CFBundleName</key><string>Perch</string>
  <key>CFBundleExecutable</key><string>Perch</string>
  <key>CFBundleIconFile</key><string>Perch</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT licence. Made by Saif Ahmed.</string>
  <key>NSDesktopFolderUsageDescription</key><string>So that a smaller or converted copy can be saved next to the file you dropped.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>So that a smaller or converted copy can be saved next to the file you dropped.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>So that a smaller or converted copy can be saved next to the file you dropped.</string>
</dict>
</plist>
PLIST

set -- --force --sign "${PERCH_SIGN:--}" ${PERCH_KEYCHAIN:+--keychain "$PERCH_KEYCHAIN"}
codesign "$@" "$app/Contents/MacOS/perch-notify"
codesign "$@" "$app"
codesign --verify --strict "$app"
echo "Built $app $version"
