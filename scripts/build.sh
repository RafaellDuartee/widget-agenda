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

# 1) Projeto do Xcode a partir do project.yml
command -v xcodegen >/dev/null || brew install xcodegen
sed "s/__VERSION__/$VERSION/g" widget/Info.plist > widget/Info.generated.plist
sed "s/__VERSION__/$VERSION/g" app/Info.plist > app/Info.generated.plist
xcodegen generate --quiet

# 2) App e extensao do widget, universais (arm64 e x86_64)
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

# 3) Previas em PNG (so para conferencia) e icone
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
