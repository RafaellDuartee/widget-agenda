#!/bin/bash
# Monta um app por arquitetura (arm64 e x64), assina ad hoc na ordem que funcionou e gera os zips.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(tr -d '[:space:]' < VERSION)
SRC="build/xbuild/Release/Agenda.app"
test -d "$SRC"
rm -rf out && mkdir -p out

thin() {
  # $1 = binario, $2 = arquitetura que fica
  local archs
  archs=$(lipo -archs "$1")
  if [ "$archs" = "$2" ]; then return 0; fi
  lipo "$1" -thin "$2" -output "$1.thin"
  mv "$1.thin" "$1"
}

for PAIR in "arm64:arm64" "x64:x86_64"; do
  ARCH=${PAIR%%:*}; KEEP=${PAIR##*:}
  WORK="build/work-$ARCH"
  rm -rf "$WORK" && mkdir -p "$WORK"
  APP="$WORK/Agenda.app"
  ditto "$SRC" "$APP"
  APPEX="$APP/Contents/PlugIns/AgendaWidget.appex"

  thin "$APP/Contents/MacOS/Agenda" "$KEEP"
  thin "$APPEX/Contents/MacOS/AgendaWidget" "$KEEP"
  lipo -info "$APP/Contents/MacOS/Agenda"
  lipo -info "$APPEX/Contents/MacOS/AgendaWidget"

  mkdir -p "$APP/Contents/Resources"
  cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

  # 1) assina tudo, 2) reassina o widget com a sandbox, 3) refaz o selo do app sem --deep
  codesign --force --deep --sign - "$APP"
  codesign --force --sign - --entitlements widget/Agenda.entitlements "$APPEX"
  codesign --force --sign - "$APP"
  codesign --verify --deep --strict --verbose=2 "$APP"
  echo "== entitlements do widget ($ARCH)"
  codesign -d --entitlements - "$APPEX" 2>/dev/null | head -20
  codesign -dvv "$APP" 2>&1 | grep -E "Identifier|Signature|TeamIdentifier" || true

  # Diagnostico: o sistema reconhece a extensao?
  pluginkit -a "$APPEX" || true
  pluginkit -m -v -i com.rafael.agenda.widget || true

  ditto -c -k --sequesterRsrc --keepParent "$APP" "out/Agenda-$VERSION-$ARCH.zip"
  unzip -tq "out/Agenda-$VERSION-$ARCH.zip"
done
ls -la out
