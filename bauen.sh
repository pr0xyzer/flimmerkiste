#!/bin/bash
# Baut "Flimmerkiste.app" (tvheadend + VLCKit) und legt sie in den Programme-Ordner
set -e
cd "$(dirname "$0")"
APP="Flimmerkiste.app"

# VLCKit einmalig herunterladen (ca. 85 MB)
if [ ! -d Frameworks/VLCKit.framework ]; then
  echo "Lade VLCKit (einmalig, ca. 85 MB) …"
  BASIS="https://download.videolan.org/cocoapods/prod"
  DATEI=$(curl -sL "$BASIS/" | grep -oE '"VLCKit-3\.[0-9]+\.[0-9]+-[0-9a-f]+-[0-9a-f]+\.tar\.xz"' | tr -d '"' | sort -u -V | tail -1)
  if [ -z "$DATEI" ]; then echo "VLCKit nicht gefunden – Internet prüfen."; exit 1; fi
  echo "→ $DATEI"
  TMP=$(mktemp -d)
  OK=""
  for QUELLE in "https://downloads.videolan.org/pub/cocoapods/prod" \
                "https://download.videolan.org/pub/cocoapods/prod" \
                "$BASIS"; do
    echo "Versuche $QUELLE …"
    rm -f "$TMP/vlckit.tar.xz"
    curl -fL --progress-bar "$QUELLE/$DATEI" -o "$TMP/vlckit.tar.xz" || continue
    TYP=$(file -b "$TMP/vlckit.tar.xz")
    case "$TYP" in
      *XZ*|*xz*) tar -xf "$TMP/vlckit.tar.xz" -C "$TMP" && OK=1 && break ;;
      *Zip*|*zip*) ditto -x -k "$TMP/vlckit.tar.xz" "$TMP" && OK=1 && break ;;
      *) echo "  → keine Archivdatei erhalten ($TYP)"; head -c 300 "$TMP/vlckit.tar.xz"; echo ;;
    esac
  done
  if [ -z "$OK" ]; then echo "VLCKit konnte nicht geladen werden."; exit 1; fi
  FW=$(find "$TMP" -type d -name VLCKit.framework -path '*macos*' | head -1)
  [ -z "$FW" ] && FW=$(find "$TMP" -type d -name VLCKit.framework | head -1)
  if [ -z "$FW" ]; then echo "VLCKit.framework nicht im Archiv gefunden."; exit 1; fi
  mkdir -p Frameworks
  cp -R "$FW" Frameworks/
  rm -rf "$TMP"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
# Für alle Prozessoren bauen, die VLCKit mitbringt (Apple Silicon und Intel)
ARCHS=$(lipo -archs Frameworks/VLCKit.framework/VLCKit 2>/dev/null || uname -m)
TEILE=()
for A in $ARCHS; do
  echo "Kompiliere für $A …"
  swiftc -O -target "$A-apple-macos13.0" -o "flimmerkiste-$A" main.swift \
    -F Frameworks -framework VLCKit -framework Cocoa -framework MediaPlayer \
    -import-objc-header bruecke.h \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks
  TEILE+=("flimmerkiste-$A")
done
lipo -create "${TEILE[@]}" -output "$APP/Contents/MacOS/Flimmerkiste"
rm -f flimmerkiste-arm64 flimmerkiste-x86_64
cp -R Frameworks/VLCKit.framework "$APP/Contents/Frameworks/"
cp Info.plist "$APP/Contents/Info.plist"
cp -R *.lproj Sprachen "$APP/Contents/Resources/"   # Sprachen (App-Texte, macOS-Menüs, Netzwerk-Hinweis)
echo "Erzeuge App-Symbol …"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s icon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) icon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
# Versteckte Finder-/iCloud-Zusatzinfos entfernen, sonst verweigert codesign die Signatur
xattr -cr "$APP"

# Signieren: mit „Developer ID Application“-Zertifikat, falls im Schlüsselbund vorhanden, sonst ad hoc
IDENTITAET=$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Developer ID Application: [^"]*"' | head -1 | tr -d '"')
if [ -n "$IDENTITAET" ]; then
  echo "Signiere mit: $IDENTITAET"
  RECHTE="$(mktemp -d)/rechte.plist"
  cat > "$RECHTE" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.security.cs.allow-unsigned-executable-memory</key><true/>
  <key>com.apple.security.cs.disable-library-validation</key><true/>
</dict></plist>
PLIST
  # zuerst alles Ausführbare in VLCKit, dann das Framework, zuletzt die App (mit Hardened Runtime für die Notarisierung)
  find "$APP/Contents/Frameworks" -type f | while read -r F; do
    if file "$F" | grep -q "Mach-O"; then
      codesign --force --timestamp --options runtime --sign "$IDENTITAET" "$F"
    fi
  done
  codesign --force --timestamp --options runtime --sign "$IDENTITAET" "$APP/Contents/Frameworks/VLCKit.framework"
  codesign --force --timestamp --options runtime --entitlements "$RECHTE" --sign "$IDENTITAET" "$APP"
  codesign --verify --deep --strict "$APP" && echo "Signatur in Ordnung."
else
  echo "Kein „Developer ID Application“-Zertifikat gefunden – signiere ad hoc."
  codesign --force --deep --sign - "$APP"
fi
# Mit OHNE_INSTALL=1 nur bauen, die App in /Applications bleibt unverändert (zum Testen von Updates)
if [ -n "$OHNE_INSTALL" ]; then
  echo "Fertig: $APP (nicht installiert)"
else
  rm -rf "/Applications/$APP"
  cp -R "$APP" /Applications/
  echo "Fertig: /Applications/$APP"
  touch "/Applications/$APP"
  open "/Applications/$APP"
fi
