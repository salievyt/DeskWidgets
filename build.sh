#!/bin/zsh
# Собирает DeskWidgets.app в папку build/
set -e
cd "$(dirname "$0")"
swift build -c release
APP=build/DeskWidgets.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/DeskWidgets "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
if [ ! -f build/AppIcon.icns ]; then
  swift scripts/make_icon.swift build/icon.png
  ICONSET=build/AppIcon.iconset; mkdir -p $ICONSET
  for s in 16 32 128 256 512; do
    sips -z $s $s build/icon.png --out $ICONSET/icon_${s}x${s}.png >/dev/null
    sips -z $((s*2)) $((s*2)) build/icon.png --out $ICONSET/icon_${s}x${s}@2x.png >/dev/null
  done
  iconutil -c icns $ICONSET -o build/AppIcon.icns
  rm -rf $ICONSET build/icon.png
fi
cp build/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --deep -s - "$APP"
echo "Готово: $(pwd)/$APP"
