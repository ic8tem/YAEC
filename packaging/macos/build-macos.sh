#!/bin/bash
# Crea YAEC.app, YAEC-<versione>-mac-{apple-silicon,intel}.dmg e -app.zip (nomi come in YA-MS) (su un Mac: usa iconutil e hdiutil)
set -euo pipefail
VER="$1"; OUT="${2:-dist}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
W="$(mktemp -d)"
APP="$W/YAEC.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/YAEC.exe" "$APP/Contents/Resources/"
cp "$ROOT/README.txt" "$ROOT/LICENZA.txt" "$APP/Contents/Resources/"
cp -R "$ROOT/lingue" "$APP/Contents/Resources/"
cp "$ROOT/packaging/macos/yaec-launcher" "$APP/Contents/MacOS/YAEC"
# libgdiplus con X11 (packaging/macos/build-gdiplus.sh, una cartella per architettura): senza, Mono sul Mac non
# riesce a disegnare nelle finestre di XQuartz (GdipCreateFromXDrawable_linux)
if ls -d "$ROOT"/gdiplus/gdiplus-* >/dev/null 2>&1; then
  mkdir -p "$APP/Contents/Frameworks"
  cp -R "$ROOT"/gdiplus/gdiplus-* "$APP/Contents/Frameworks/"
  ls "$APP/Contents/Frameworks"
else
  echo "ATTENZIONE: YAEC.app senza libgdiplus con X11"
fi
chmod +x "$APP/Contents/MacOS/YAEC"
iconutil -c icns "$ROOT/packaging/macos/YAEC.iconset" -o "$APP/Contents/Resources/YAEC.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>YAEC</string>
  <key>CFBundleDisplayName</key><string>YAEC - Yet Another EME Calc</string>
  <key>CFBundleIdentifier</key><string>it.ic8tem.yaec</string>
  <key>CFBundleVersion</key><string>${VER}</string>
  <key>CFBundleShortVersionString</key><string>${VER}</string>
  <key>CFBundleExecutable</key><string>YAEC</string>
  <key>CFBundleIconFile</key><string>YAEC</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>10.13</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
# zip dell'app e immagine disco con il collegamento ad Applicazioni, per Apple Silicon e Intel:
# il contenuto è lo stesso (YAEC.exe gira con Mono), cambia solo il nome come nelle altre distribuzioni
D="$W/dmg"; mkdir -p "$D"
cp -R "$APP" "$D/"
ln -s /Applications "$D/Applications"
cp "$ROOT/README.txt" "$D/README.txt"
cp -R "$ROOT/lingue" "$D/"
for A in apple-silicon intel; do
  ( cd "$W" && ditto -c -k --keepParent YAEC.app "$OUT/YAEC-${VER}-mac-${A}-app.zip" )
  # sui Mac di GitHub hdiutil a volte risponde «Resource busy»: si riprova qualche volta
  for t in 1 2 3 4 5; do
    hdiutil create -volname "YAEC ${VER}" -srcfolder "$D" -ov -format UDZO "$OUT/YAEC-${VER}-mac-${A}.dmg" && break
    [ "$t" = 5 ] && exit 1
    echo "hdiutil: nuovo tentativo tra $((t*5)) s"; sleep $((t*5))
  done
done
ls -l "$OUT"
