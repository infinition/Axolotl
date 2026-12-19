#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Axolotl"
IDENTIFIER="com.infinition.Axolotl"
OUTPUT="$ROOT/dist"
INSTALL=false
MAKE_DMG=false
DISABLE_SANDBOX_FLAG=""

for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=true ;;
    --dmg) MAKE_DMG=true ;;
    --disable-sandbox) DISABLE_SANDBOX_FLAG="--disable-sandbox" ;;
    --output=*) OUTPUT="${arg#--output=}" ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

mkdir -p "$OUTPUT"
cd "$ROOT"
if [ -n "$DISABLE_SANDBOX_FLAG" ]; then
  swift build --disable-sandbox -c release
  BIN="$(swift build --disable-sandbox -c release --show-bin-path)/Axolotl"
else
  swift build -c release
  BIN="$(swift build -c release --show-bin-path)/Axolotl"
fi

PRODUCTS="$(dirname "$BIN")"
APP="$OUTPUT/$APP_NAME.app"
CONTENTS="$APP/Contents"
RESOURCES="$CONTENTS/Resources"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$RESOURCES"
cp "$BIN" "$CONTENTS/MacOS/$APP_NAME"
cp "$PRODUCTS/AxolotlSignal" "$CONTENTS/MacOS/"
cp -R "$PRODUCTS"/Axolotl_*.bundle "$PRODUCTS"/ZIPFoundation_*.bundle "$RESOURCES/"

swift scripts/generate_icon.swift "$ROOT/Assets/axolotl-icon-source.png" "$OUTPUT/axolotl-icon.png"
mkdir -p "$ROOT/.github"
cp "$OUTPUT/axolotl-icon.png" "$ROOT/.github/axolotl.png"

rm -rf "$OUTPUT/Axolotl.iconset"
mkdir -p "$OUTPUT/Axolotl.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$OUTPUT/axolotl-icon.png" --out "$OUTPUT/Axolotl.iconset/icon_${size}x${size}.png" >/dev/null
  doubled=$((size * 2))
  sips -z "$doubled" "$doubled" "$OUTPUT/axolotl-icon.png" --out "$OUTPUT/Axolotl.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
if ! iconutil -c icns "$OUTPUT/Axolotl.iconset" -o "$RESOURCES/Axolotl.icns" 2>/dev/null; then
  python3 - "$OUTPUT/Axolotl.iconset" "$RESOURCES/Axolotl.icns" <<'PY'
import pathlib, struct, sys
src, dst = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
mapping = [
    ("icp4", "icon_16x16.png"),
    ("ic11", "icon_16x16@2x.png"),
    ("icp5", "icon_32x32.png"),
    ("ic12", "icon_32x32@2x.png"),
    ("ic07", "icon_128x128.png"),
    ("ic13", "icon_128x128@2x.png"),
    ("ic08", "icon_256x256.png"),
    ("ic14", "icon_256x256@2x.png"),
    ("ic09", "icon_512x512.png"),
    ("ic10", "icon_512x512@2x.png"),
]
chunks = bytearray()
for code, name in mapping:
    data = (src / name).read_bytes()
    chunks += code.encode("ascii") + struct.pack(">I", len(data) + 8) + data
dst.write_bytes(b"icns" + struct.pack(">I", len(chunks) + 8) + chunks)
PY
fi
rm -rf "$OUTPUT/Axolotl.iconset" "$OUTPUT/axolotl-icon.png"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>fr</string>
  <key>CFBundleDisplayName</key><string>Axolotl</string>
  <key>CFBundleExecutable</key><string>Axolotl</string>
  <key>CFBundleIconFile</key><string>Axolotl</string>
  <key>CFBundleIdentifier</key><string>$IDENTIFIER</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>Axolotl</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSBonjourServices</key><array><string>_axo-play._tcp</string></array>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
</dict>
</plist>
PLIST

for lang in en fr; do
  usage="$(plutil -extract cal_usage raw -o - "$ROOT/Sources/AxolotlKit/Resources/locales/$lang.json")"
  network="$(plutil -extract lan_usage raw -o - "$ROOT/Sources/AxolotlKit/Resources/locales/$lang.json")"
  camera="$(plutil -extract camera_usage raw -o - "$ROOT/Sources/AxolotlKit/Resources/locales/$lang.json")"
  reminders="$(plutil -extract reminder_usage raw -o - "$ROOT/Sources/AxolotlKit/Resources/locales/$lang.json")"
  audio="$(plutil -extract audio_usage raw -o - "$ROOT/Sources/AxolotlKit/Resources/locales/$lang.json")"
  automation="$(plutil -extract media_usage raw -o - "$ROOT/Sources/AxolotlKit/Resources/locales/$lang.json")"
  mkdir -p "$RESOURCES/$lang.lproj"
  printf '"NSCalendarsFullAccessUsageDescription" = "%s";\n' "$usage" > "$RESOURCES/$lang.lproj/InfoPlist.strings"
  printf '"NSAudioCaptureUsageDescription" = "%s";\n' "$audio" >> "$RESOURCES/$lang.lproj/InfoPlist.strings"
  printf '"NSAppleEventsUsageDescription" = "%s";\n' "$automation" >> "$RESOURCES/$lang.lproj/InfoPlist.strings"
  printf '"NSRemindersFullAccessUsageDescription" = "%s";\n' "$reminders" >> "$RESOURCES/$lang.lproj/InfoPlist.strings"
  printf '"NSCameraUsageDescription" = "%s";\n' "$camera" >> "$RESOURCES/$lang.lproj/InfoPlist.strings"
  printf '"NSLocalNetworkUsageDescription" = "%s";\n' "$network" >> "$RESOURCES/$lang.lproj/InfoPlist.strings"
  if [ "$lang" = fr ]; then
    plutil -insert NSLocalNetworkUsageDescription -string "$network" "$CONTENTS/Info.plist"
    plutil -insert NSCameraUsageDescription -string "$camera" "$CONTENTS/Info.plist"
    plutil -insert NSRemindersFullAccessUsageDescription -string "$reminders" "$CONTENTS/Info.plist"
    plutil -insert NSAudioCaptureUsageDescription -string "$audio" "$CONTENTS/Info.plist"
    plutil -insert NSAppleEventsUsageDescription -string "$automation" "$CONTENTS/Info.plist"
    plutil -insert NSCalendarsFullAccessUsageDescription -string "$usage" "$CONTENTS/Info.plist"
  fi
done

bash scripts/build_media.sh "$CONTENTS"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$RESOURCES/"
codesign --force --deep --sign - --identifier "$IDENTIFIER" "$APP"

if [ "$INSTALL" = true ]; then
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$APP" "/Applications/$APP_NAME.app"
fi

if [ "$MAKE_DMG" = true ]; then
  DMG_ROOT="$OUTPUT/dmg-root"
  rm -rf "$DMG_ROOT" "$OUTPUT/$APP_NAME.dmg"
  mkdir -p "$DMG_ROOT"
  ditto "$APP" "$DMG_ROOT/$APP_NAME.app"
  ln -s /Applications "$DMG_ROOT/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_ROOT" -ov -format UDZO "$OUTPUT/$APP_NAME.dmg"
  rm -rf "$DMG_ROOT"
fi

echo "Built $APP"
