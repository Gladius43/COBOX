#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
app="$root/dist/COBOX.app"
mode="${1:-run}"
case "$mode" in run|--verify|--debug|--logs|--telemetry|--build) ;; *) exit 2 ;; esac
swift build --product COBOX
binary="$(swift build --show-bin-path)/COBOX"
project_pids() {
    while IFS= read -r pid; do
        if [[ "$(ps -p "$pid" -o comm=)" == "$app/Contents/MacOS/COBOX" ]]; then
            echo "$pid"
        fi
    done < <(pgrep -x COBOX || true)
}
if [[ "$mode" != --build ]]; then
    while IFS= read -r pid; do
        kill -TERM "$pid"
    done < <(project_pids)
elif [[ -n "$(project_pids)" ]]; then
    echo "Quit the project copy of COBOX before replacing its binary." >&2
    exit 1
fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/COBOX.iconset
cp "$binary" "$app/Contents/MacOS/COBOX"
if [[ ! -f "$app/Contents/Resources/COBOX.icns" || script/Icon.swift -nt "$app/Contents/Resources/COBOX.icns" ]]; then
    swift script/Icon.swift .build/COBOX.iconset
    iconutil -c icns .build/COBOX.iconset -o "$app/Contents/Resources/COBOX.icns"
fi
for locale in en uk; do
    dir="$app/Contents/Resources/$locale.lproj"
    mkdir -p "$dir"
    for table in Localizable InfoPlist; do
        plutil -lint "Resources/$locale.lproj/$table.strings"
        cp "Resources/$locale.lproj/$table.strings" "$dir/"
    done
done
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>uk</string></array>
  <key>CFBundleExecutable</key><string>COBOX</string>
  <key>CFBundleIdentifier</key><string>local.cobox.timebox</string>
  <key>CFBundleName</key><string>COBOX</string>
  <key>CFBundleIconFile</key><string>COBOX</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>CFBundleShortVersionString</key><string>2.1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSBluetoothAlwaysUsageDescription</key>
  <string>COBOX sends Codex percentages, weather and pixel art to your Divoom TimeBox over Bluetooth.</string>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
case "$mode" in
  --build) exit 0 ;;
  --debug) exec lldb -- "$app/Contents/MacOS/COBOX" ;;
esac
/usr/bin/open "$app"
case "$mode" in
  --verify) sleep 3; pids="$(project_pids)"; [[ -n "$pids" ]]; echo "$pids" ;;
  --logs|--telemetry) /usr/bin/log stream --info --style compact --predicate 'subsystem == "local.cobox.timebox"' ;;
esac
