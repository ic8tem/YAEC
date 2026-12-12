#!/bin/bash
# libgdiplus con X11 per YAEC.app (una cartella per architettura: gdiplus-x86_64 o gdiplus-arm64)
#
# Perché: su macOS le finestre Windows Forms di Mono a 64 bit passano da X11 (XQuartz), ma la libgdiplus che
# Mono installa è compilata senza X11 (e così quella di Homebrew, --without-x11): YAEC si ferma subito con
# «EntryPointNotFoundException: GdipCreateFromXDrawable_linux» (registro del 01/12/2026, Mono 6.12 x86_64).
# Qui si compila libgdiplus 6.2 con cairo-xlib di Homebrew e si raccolgono tutte le librerie che usa in una
# cartella sola (percorsi @loader_path), libX11 compresa: Mono userà la stessa libX11, così ce n'è una sola.
#
# Uso (su un Mac con Homebrew, nell'architettura voluta): build-gdiplus.sh <cartella di uscita>
set -euo pipefail
OUT="${1:-dist-gdiplus}"
ARCH="$(uname -m)"
VER=6.2
SHA="683adb7d99d03f6ee7985173a206a2243f76632682334ced4cae2fcd20c83bc9"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
DEST="$OUT/gdiplus-$ARCH"
rm -rf "$DEST"; mkdir -p "$DEST"
W="$(mktemp -d)"

# Homebrew senza aggiornamenti automatici: sul Mac Intel di GitHub l'aggiornamento dei pacchetti già installati
# poteva durare oltre 30 minuti (12/12/2026); bastano le versioni presenti
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_UPGRADE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 HOMEBREW_NO_INSTALL_CLEANUP=1
brew install pkgconf cairo glib giflib jpeg-turbo libtiff libexif libpng freetype fontconfig libx11 dylibbundler >/dev/null
BREW="$(brew --prefix)"
export PKG_CONFIG_PATH="$BREW/lib/pkgconfig:$BREW/share/pkgconfig"
pkg-config --exists cairo-xlib || { echo "cairo di Homebrew senza cairo-xlib"; exit 1; }

curl -fsSL -o "$W/libgdiplus.tar.gz" "https://dl.winehq.org/mono/sources/libgdiplus/libgdiplus-$VER.tar.gz"
GOT="$(shasum -a 256 "$W/libgdiplus.tar.gz" | cut -d' ' -f1)"
echo "libgdiplus-$VER.tar.gz sha256 $GOT"
if [ -n "$SHA" ] && [ "$GOT" != "$SHA" ]; then echo "sha256 diverso dall'atteso $SHA"; exit 1; fi
tar xzf "$W/libgdiplus.tar.gz" -C "$W"
cd "$W/libgdiplus-$VER"
INC=""; LIBS_L=""
for k in jpeg-turbo libtiff giflib libexif libpng libx11 libxrender libxext libxcb libxau libxdmcp xorgproto cairo glib fontconfig freetype pixman; do
  P="$(brew --prefix "$k" 2>/dev/null)" || continue
  [ -d "$P/include" ] && INC="$INC -I$P/include"; [ -d "$P/lib" ] && LIBS_L="$LIBS_L -L$P/lib"
  [ -d "$P/lib/pkgconfig" ] && PKG_CONFIG_PATH="$P/lib/pkgconfig:$PKG_CONFIG_PATH"
  [ -d "$P/share/pkgconfig" ] && PKG_CONFIG_PATH="$P/share/pkgconfig:$PKG_CONFIG_PATH"
done
export PKG_CONFIG_PATH
# niente --with-x11: nel configure.ac di libgdiplus qualsiasi --with-x11/--without-x11 spegne X11
echo "x11: $(pkg-config --modversion x11) · cairo-xlib: $(pkg-config --modversion cairo-xlib)"
./configure --prefix="$W/inst" --disable-dependency-tracking --disable-silent-rules \
  CPPFLAGS="-I$BREW/include$INC" CFLAGS="-O2" LDFLAGS="-L$BREW/lib$LIBS_L" | tail -25
make -j"$(sysctl -n hw.ncpu)" >/dev/null
make install >/dev/null
LIB="$W/inst/lib/libgdiplus.0.dylib"
nm -gU "$LIB" > "$W/simboli.txt"; grep -q "_GdipCreateFromXDrawable_linux" "$W/simboli.txt" || { echo "libgdiplus compilata senza X11"; exit 1; }

# la libreria e tutte le sue dipendenze di Homebrew nella stessa cartella, con percorsi @loader_path
cp "$LIB" "$DEST/libgdiplus.0.dylib"
chmod u+w "$DEST/libgdiplus.0.dylib"
install_name_tool -id "@loader_path/libgdiplus.0.dylib" "$DEST/libgdiplus.0.dylib"
dylibbundler -of -b -x "$DEST/libgdiplus.0.dylib" -d "$DEST" -p "@loader_path/" >/dev/null
# libX11 deve esserci anche se fosse caricata solo indirettamente: Mono la apre per nome
[ -f "$DEST/libX11.6.dylib" ] || { cp "$BREW/opt/libx11/lib/libX11.6.dylib" "$DEST/"; chmod u+w "$DEST/libX11.6.dylib"; dylibbundler -of -b -x "$DEST/libX11.6.dylib" -d "$DEST" -p "@loader_path/" >/dev/null; }
# Xinerama serve a Mono per gli schermi multipli (se manca usa uno schermo solo)
if [ -f "$BREW/opt/libxinerama/lib/libXinerama.1.dylib" ]; then :; else brew install libxinerama >/dev/null || true; fi
if [ -f "$BREW/opt/libxinerama/lib/libXinerama.1.dylib" ] && [ ! -f "$DEST/libXinerama.1.dylib" ]; then
  cp "$BREW/opt/libxinerama/lib/libXinerama.1.dylib" "$DEST/"; chmod u+w "$DEST/libXinerama.1.dylib"
  dylibbundler -of -b -x "$DEST/libXinerama.1.dylib" -d "$DEST" -p "@loader_path/" >/dev/null
fi
for f in "$DEST"/*.dylib; do install_name_tool -id "@loader_path/$(basename "$f")" "$f" 2>/dev/null || true; done
# dopo install_name_tool le firme non valgono più: firma ad hoc (su Apple Silicon senza firma non si caricano)
codesign --force -s - "$DEST"/*.dylib >/dev/null

# fontconfig: la configurazione di Homebrew non c'è sul Mac di chi usa YAEC, se ne mette una con i caratteri di macOS
cat > "$DEST/fonts.conf" <<'CONF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <dir>/System/Library/Fonts</dir>
  <dir>/System/Library/Fonts/Supplemental</dir>
  <dir>/Library/Fonts</dir>
  <dir>~/Library/Fonts</dir>
  <dir>/opt/X11/share/fonts</dir>
  <cachedir>~/Library/Application Support/YAEC/data/fontconfig</cachedir>
  <alias><family>sans-serif</family><prefer><family>Helvetica</family><family>Arial</family></prefer></alias>
  <alias><family>serif</family><prefer><family>Times</family><family>Times New Roman</family></prefer></alias>
  <alias><family>monospace</family><prefer><family>Menlo</family><family>Courier New</family></prefer></alias>
</fontconfig>
CONF
cp "$W/libgdiplus-$VER/COPYING" "$DEST/COPYING-libgdiplus.txt" 2>/dev/null || true

# controllo: nessun riferimento rimasto a Homebrew
if otool -L "$DEST"/*.dylib | grep -E "^\s+$BREW|/opt/homebrew|/usr/local/(opt|Cellar|lib)"; then
  echo "riferimenti a Homebrew rimasti"; exit 1
fi
echo "== $DEST"; ls -l "$DEST"; du -sh "$DEST"
otool -L "$DEST/libgdiplus.0.dylib"
