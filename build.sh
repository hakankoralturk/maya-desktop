#!/bin/bash
# ./build.sh            derler: build/Maya.app
# ./build.sh install    derler, Uygulamalar klasörüne kurar ve açar
# ./build.sh package    Apple Silicon + Intel için derler, kurulum dosyasını hazırlar: build/Maya-<sürüm>.dmg
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-}"
APP="build/Maya.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
ARCHS="$(uname -m)"
[ "$MODE" = "package" ] && ARCHS="arm64 x86_64"

rm -rf "$APP" build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset

echo "→ Derleniyor ($ARCHS)…"
PIDS=""; SLICES=""
for a in $ARCHS; do
    swiftc -O -wmo -swift-version 5 -target "$a-apple-macos14.0" Sources/*.swift -o "build/Maya-$a" &
    PIDS="$PIDS $!"; SLICES="$SLICES build/Maya-$a"
done
for p in $PIDS; do wait "$p"; done
lipo -create $SLICES -output "$APP/Contents/MacOS/Maya"
rm -f $SLICES

echo "→ Simge çiziliyor…"
"$APP/Contents/MacOS/Maya" --render-icon build/icon-1024.png
for s in 16 32 128 256 512; do
    sips -z $s $s build/icon-1024.png --out "build/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) build/icon-1024.png --out "build/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cp Resources/Info.plist "$APP/Contents/Info.plist"
# hardened runtime: başka programlar uygulamanın içine kod yükleyemez
codesign --force --options runtime --sign - "$APP" 2>/dev/null
codesign --verify --strict "$APP"
echo "✓ Hazır: $APP"

if [ "$MODE" = "install" ]; then
    # aynı adda başka bir uygulama varsa dokunma
    if [ -e /Applications/Maya.app ]; then
        ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" /Applications/Maya.app/Contents/Info.plist 2>/dev/null || true)
        if [ "$ID" != "app.maya.desktopcat" ]; then
            echo "✗ /Applications/Maya.app başka bir uygulama ($ID). Silinmedi, kurulum durdu." >&2
            exit 1
        fi
    fi
    osascript -e 'tell application id "app.maya.desktopcat" to quit' >/dev/null 2>&1 || true
    sleep 0.5
    rm -rf /Applications/Maya.app
    cp -R "$APP" /Applications/
    rm -rf "$APP"      # Spotlight ve Launchpad'de iki Maya görünmesin
    open /Applications/Maya.app
    echo "✓ /Applications/Maya.app kuruldu ve açıldı"
fi

if [ "$MODE" = "package" ]; then
    echo "→ Kurulum dosyası hazırlanıyor…"
    DMG="build/Maya-$VERSION.dmg"
    STAGE=$(mktemp -d)
    trap 'rm -rf "$STAGE"' EXIT
    mkdir "$STAGE/disk"
    cp -R "$APP" "$STAGE/disk/"
    ln -s /Applications "$STAGE/disk/Applications"
    cp Resources/Kurulum.txt "$STAGE/disk/"
    rm -f "$DMG"
    for i in 1 2 3; do      # disk bazen kısa süre meşgul olur
        hdiutil create -quiet -ov -volname "Maya" -srcfolder "$STAGE/disk" -fs HFS+ -format UDZO "$DMG" && break
        [ $i = 3 ] && exit 1
        sleep 3
    done
    hdiutil verify -quiet "$DMG"
    rm -rf "$APP"
    (cd build && shasum -a 256 "Maya-$VERSION.dmg" > "Maya-$VERSION.dmg.sha256")
    echo "✓ $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
fi
