#!/bin/bash
# Compila o app e o widget (xcodebuild, com o projeto gerado pelo XcodeGen), as previas em PNG e o icone.
# Roda num Mac do GitHub Actions. Nada e compilado no Mac do Rafael.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(tr -d '[:space:]' < VERSION)
SDK=$(xcrun --show-sdk-path --sdk macosx)
OUT=build
rm -rf "$OUT" && mkdir -p "$OUT"
swiftc --version
xcodebuild -version

# 1) XcodeGen: binario pronto do lancamento, com versao e SHA-256 fixos.
# O "brew install xcodegen" compila do zero na maquina Intel (8 minutos), por isso nao usamos.
XCODEGEN_VERSION=2.49.0
XCODEGEN_SHA256=ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53
TOOLS="$OUT/tools"
mkdir -p "$TOOLS"
curl -fsSL --retry 3 -o "$TOOLS/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip"
echo "$XCODEGEN_SHA256  $TOOLS/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$TOOLS/xcodegen.zip" -d "$TOOLS"
XCODEGEN=$(find "$TOOLS" -type f -name xcodegen | head -1)
test -n "$XCODEGEN"
chmod +x "$XCODEGEN"
lipo -archs "$XCODEGEN" || true
"$XCODEGEN" --version

# 2) Projeto do Xcode a partir do project.yml
sed "s/__VERSION__/$VERSION/g" widget/Info.plist > widget/Info.generated.plist
sed "s/__VERSION__/$VERSION/g" app/Info.plist > app/Info.generated.plist
"$XCODEGEN" generate --quiet

# 3) App e extensao do widget, universais (arm64 e x86_64)
if ! xcodebuild -project Agenda.xcodeproj -target Agenda -configuration Release \
     SYMROOT="$PWD/$OUT/xbuild" OBJROOT="$PWD/$OUT/xobj" build > "$OUT/xcodebuild.log" 2>&1; then
  echo "== erros do xcodebuild"
  grep -E "error:" "$OUT/xcodebuild.log" | sort -u | head -60 || true
  echo "== fim do log"
  tail -40 "$OUT/xcodebuild.log"
  exit 1
fi
tail -6 "$OUT/xcodebuild.log"
echo "== avisos do compilador"
grep -E "warning:" "$OUT/xcodebuild.log" | sort -u | head -30 || true

APP="$OUT/xbuild/Release/Agenda.app"
APPEX="$APP/Contents/PlugIns/AgendaWidget.appex"
test -d "$APP"
test -d "$APPEX"
plutil -p "$APP/Contents/Info.plist" | grep -E "CFBundleShortVersionString|LSUIElement|CFBundleIdentifier"
plutil -p "$APPEX/Contents/Info.plist" | grep -E "CFBundleShortVersionString|CFBundleIdentifier|NSExtensionPointIdentifier"
lipo -info "$APP/Contents/MacOS/Agenda"
lipo -info "$APPEX/Contents/MacOS/AgendaWidget"
codesign -d --entitlements - "$APPEX" 2>/dev/null | head -20 || true

# 4) Previas em PNG (so para conferencia) e icone
APP_SRC=$(ls app/Sources/*.swift | grep -v AgendaApp.swift)
# shellcheck disable=SC2086
swiftc -O -parse-as-library -swift-version 5 -module-name AgendaPreview -sdk "$SDK" \
  -target "$(uname -m)-apple-macos14.0" \
  shared/Model.swift widget/WidgetViews.swift $APP_SRC preview/Preview.swift -o "$OUT/preview"
"$OUT/preview" "$OUT/previews"
test -s "$OUT/previews/icon-1024.png"

ICONSET="$OUT/AppIcon.iconset"
mkdir -p "$ICONSET"
for S in 16 32 128 256 512; do
  D=$((S * 2))
  sips -z "$S" "$S" "$OUT/previews/icon-1024.png" --out "$ICONSET/icon_${S}x${S}.png" >/dev/null
  sips -z "$D" "$D" "$OUT/previews/icon-1024.png" --out "$ICONSET/icon_${S}x${S}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$OUT/AppIcon.icns"
test -s "$OUT/AppIcon.icns"
echo "build pronto"
