#!/bin/bash
# YAEC - installazione su macOS con un solo comando (dalla 1.9.18)
#
#   curl -fsSL https://raw.githubusercontent.com/ic8tem/YAEC/main/packaging/macos/install.sh | bash
#
# - installa Mono (pacchetto ufficiale 6.12.0.206) e XQuartz (ultima release) se mancano, con la password del Mac
# - su Apple Silicon con un Mono solo Intel installa Rosetta
# - scarica l'ultima YAEC.app da GitHub, ne controlla lo SHA256, la mette in Applicazioni senza il blocco di Gatekeeper
# - avvia YAEC
# Dopo questo passaggio YAEC si aggiorna da solo: lo fa il lanciatore di YAEC.app, anche se una versione non partisse.
set -u
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
die() { printf '\n\033[31m%s\033[0m\n' "$*"; exit 1; }
[ "$(uname -s)" = "Darwin" ] || die "This script is for macOS."
MAC="$(uname -m)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
NOPROMPT="${YAEC_INSTALL_NO_OPEN:-}"

say "YAEC installer for macOS ($MAC, macOS $(sw_vers -productVersion))"

# --- Mono ---
MONO=/Library/Frameworks/Mono.framework/Versions/Current/Commands/mono
if [ -x "$MONO" ] || command -v mono >/dev/null 2>&1; then
  echo "Mono: $({ [ -x "$MONO" ] && "$MONO" --version || mono --version; } 2>/dev/null | head -1)"
else
  say "Installing Mono 6.12.0.206 (about 300 MB, your Mac password is needed)…"
  curl -fL --progress-bar -o "$T/mono.pkg" "https://download.mono-project.com/archive/6.12.0/macos-10-universal/MonoFramework-MDK-6.12.0.206.macos10.xamarin.universal.pkg" \
    || die "Mono download failed: install it from https://www.mono-project.com/download/stable/ and run this command again."
  sudo installer -pkg "$T/mono.pkg" -target / || die "Mono installation failed."
fi

# --- Rosetta (Apple Silicon con Mono solo Intel) ---
if [ "$MAC" = "arm64" ]; then
  REAL=/Library/Frameworks/Mono.framework/Versions/Current/bin/mono-sgen64
  if [ -f "$REAL" ] && ! lipo -archs "$REAL" 2>/dev/null | grep -q arm64 && [ ! -f /Library/Apple/usr/share/rosetta/rosetta ]; then
    say "Installing Rosetta (Mono for the Mac runs as an Intel program)…"
    sudo softwareupdate --install-rosetta --agree-to-license || die "Rosetta installation failed."
  fi
fi

# --- XQuartz ---
if [ -d /Applications/Utilities/XQuartz.app ] || [ -d /Applications/XQuartz.app ]; then
  echo "XQuartz: $(defaults read /Applications/Utilities/XQuartz.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo installed)"
else
  XU="$(curl -fsSI -m 15 -o /dev/null -w '%{redirect_url}' https://github.com/XQuartz/XQuartz/releases/latest)"
  XV="${XU##*/tag/XQuartz-}"
  case "$XV" in [0-9]*) ;; *) die "Cannot find the latest XQuartz: install it from https://www.xquartz.org and run this command again.";; esac
  say "Installing XQuartz $XV (your Mac password is needed)…"
  curl -fL --progress-bar -o "$T/xquartz.pkg" "https://github.com/XQuartz/XQuartz/releases/download/XQuartz-$XV/XQuartz-$XV.pkg" \
    || die "XQuartz download failed: install it from https://www.xquartz.org and run this command again."
  sudo installer -pkg "$T/xquartz.pkg" -target / || die "XQuartz installation failed."
  XQ_NUOVO=1
fi

# --- YAEC ---
U="$(curl -fsSI -m 15 -o /dev/null -w '%{redirect_url}' https://github.com/ic8tem/YAEC/releases/latest)"
V="${U##*/tag/}"; V="${V#v}"
case "$V" in [0-9]*.[0-9]*) ;; *) die "Cannot read the latest YAEC version from GitHub.";; esac
SUF=intel; [ "$MAC" = "arm64" ] && SUF=apple-silicon
Z="YAEC-$V-mac-$SUF-app.zip"
say "Downloading YAEC ${V}…"
curl -fL --progress-bar -o "$T/$Z" "https://github.com/ic8tem/YAEC/releases/download/v$V/$Z" || die "YAEC download failed."
ATTESO="$(curl -fsSL "https://github.com/ic8tem/YAEC/releases/download/v$V/SHA256SUMS.txt" | awk -v f="$Z" '$2==f || $2=="*"f {print $1}' | head -1)"
SHA="$(shasum -a 256 "$T/$Z" | cut -d' ' -f1)"
[ -n "$ATTESO" ] && [ "$ATTESO" = "$SHA" ] || die "SHA256 check failed for $Z (expected ${ATTESO:-?}, got $SHA)."
echo "SHA256 OK"
ditto -x -k "$T/$Z" "$T/x" && [ -f "$T/x/YAEC.app/Contents/Resources/YAEC.exe" ] || die "The downloaded archive is not valid."
xattr -dr com.apple.quarantine "$T/x/YAEC.app" 2>/dev/null

DEST=/Applications
if [ ! -w "$DEST" ] || { [ -d "$DEST/YAEC.app" ] && [ ! -w "$DEST/YAEC.app" ]; }; then
  DEST="$HOME/Applications"; mkdir -p "$DEST"
fi
pkill -f "YAEC.app/Contents/Resources/YAEC.exe" 2>/dev/null
rm -rf "$DEST/YAEC.app"
ditto "$T/x/YAEC.app" "$DEST/YAEC.app" || die "Cannot copy YAEC.app to $DEST."
xattr -dr com.apple.quarantine "$DEST/YAEC.app" 2>/dev/null
rm -f "$HOME/Library/Application Support/YAEC/data/ultimo-avvio-fallito"
say "YAEC $V installed in $DEST/YAEC.app"
[ -n "${XQ_NUOVO:-}" ] && echo "XQuartz was just installed: if the YAEC window does not appear, log out of macOS and back in, then open YAEC again."
echo "From now on YAEC updates itself. If it ever stops at startup, it offers to send an error report to the author."
[ -z "$NOPROMPT" ] && open "$DEST/YAEC.app"
exit 0
